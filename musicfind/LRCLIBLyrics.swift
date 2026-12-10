import Foundation

nonisolated struct SyncedLyricLine: Identifiable, Equatable, Sendable {
    let timestamp: TimeInterval
    let text: String
    var glyphTimes: [TimeInterval] = []
    var hasInlineTiming = false

    var id: String {
        "\(timestamp)-\(text)"
    }
}

nonisolated struct LRCLIBLyricsQuery: Hashable, Sendable {
    let storeID: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let duration: Int?

    init(trackName: String, artistName: String, albumName: String?, duration: TimeInterval?, storeID: String? = nil) {
        self.storeID = storeID
        self.trackName = trackName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.artistName = artistName.trimmingCharacters(in: .whitespacesAndNewlines)

        let trimmedAlbum = albumName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.albumName = trimmedAlbum?.isEmpty == false ? trimmedAlbum : nil

        if let duration, duration.isFinite, duration > 0 {
            self.duration = Int(duration.rounded())
        } else {
            self.duration = nil
        }
    }
}

actor LRCLIBLyricsService {
    static let shared = LRCLIBLyricsService()

    private struct Response: Decodable {
        let duration: Double?
        let instrumental: Bool
        let syncedLyrics: String?
    }

    private var cache: [LRCLIBLyricsQuery: [SyncedLyricLine]] = [:]
    private var missingQueries: [LRCLIBLyricsQuery: Date] = [:]
    private var activeTasks: [LRCLIBLyricsQuery: Task<[SyncedLyricLine]?, Never>] = [:]

    func lyrics(for query: LRCLIBLyricsQuery) async -> [SyncedLyricLine]? {
        guard query.trackName.isEmpty == false, query.artistName.isEmpty == false else {
            return nil
        }
        if let cached = cache[query] {
            return cached
        }
        if let missingDate = missingQueries[query] {
            if Date().timeIntervalSince(missingDate) < 20 {
                return nil
            }
            missingQueries[query] = nil
        }
        if let activeTask = activeTasks[query] {
            return await activeTask.value
        }

        let task = Task<[SyncedLyricLine]?, Never> {
            await Self.fetch(query: query)
        }
        activeTasks[query] = task
        let result = await task.value
        activeTasks[query] = nil

        if let result, result.isEmpty == false {
            cache[query] = result
        } else {
            missingQueries[query] = Date()
        }
        return result
    }

    private static func fetch(query: LRCLIBLyricsQuery) async -> [SyncedLyricLine]? {
        if let id = query.storeID, id != "0", !id.isEmpty,
           id.utf8.allSatisfy({ (48...57).contains($0) }),
           let url = URL(string: "https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/am-lyrics/\(id).eslrc") {
            let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 4)
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200,
               let source = String(data: data, encoding: .utf8) {
                let lines = LRCLIBLRCParser.parse(source)
                if lines.contains(where: \.hasInlineTiming) { return lines }
            }
        }
        if let detailedResult = await fetch(query: query, includeDetails: true) {
            return detailedResult
        }

        // Some catalogs repeat the same contributor in two title suffixes.
        // Remove the duplicate credit only when both name the same artist.
        let normalizedTitle = query.trackName.replacingOccurrences(
            of: #"(?i)(\((?:duet with|with|feat\.?)\s+([^()]+)\))\s*\[(?:duet with|with|feat\.?)\s+\2\]$"#,
            with: "$1", options: .regularExpression)
        if normalizedTitle != query.trackName {
            let alternate = LRCLIBLyricsQuery(trackName: normalizedTitle, artistName: query.artistName,
                                              albumName: query.albumName, duration: query.duration.map(Double.init))
            if let lines = await fetch(query: alternate, includeDetails: true) { return lines }
            if let lines = await fetch(query: alternate, includeDetails: false) { return lines }
        }
        if query.albumName != nil || query.duration != nil,
           let basicResult = await fetch(query: query, includeDetails: false) {
            return basicResult
        }
        return await search(query: query)
    }

    private static func fetch(
        query: LRCLIBLyricsQuery,
        includeDetails: Bool
    ) async -> [SyncedLyricLine]? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: query.trackName),
            URLQueryItem(name: "artist_name", value: query.artistName)
        ]
        if includeDetails, let albumName = query.albumName {
            items.append(URLQueryItem(name: "album_name", value: albumName))
        }
        if includeDetails, let duration = query.duration {
            items.append(URLQueryItem(name: "duration", value: String(duration)))
        }
        components?.queryItems = items

        guard let url = components?.url else { return nil }
        var request = URLRequest(
            url: url,
            cachePolicy: .returnCacheDataElseLoad,
            timeoutInterval: 8
        )
        request.setValue(
            "FlipMusic/1.0 (https://github.com/cruzx/musicfind)",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return nil }
            guard (200..<300).contains(httpResponse.statusCode) else {
                return nil
            }
            let payload = try JSONDecoder().decode(Response.self, from: data)
            guard query.duration.map({ abs((payload.duration ?? Double($0)) - Double($0)) <= 3 }) ?? true,
                  payload.instrumental == false,
                  let syncedLyrics = payload.syncedLyrics else {
                return nil
            }
            let lines = LRCLIBLRCParser.parse(syncedLyrics)
            return lines.isEmpty ? nil : lines
        } catch {
            return nil
        }
    }

    private static func search(query: LRCLIBLyricsQuery) async -> [SyncedLyricLine]? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: query.trackName),
            URLQueryItem(name: "artist_name", value: query.artistName)
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(
            url: url,
            cachePolicy: .returnCacheDataElseLoad,
            timeoutInterval: 8
        )
        request.setValue(
            "FlipMusic/1.0 (https://github.com/cruzx/musicfind)",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode) else { return nil }
            let matches = try JSONDecoder().decode([Response].self, from: data)
            for match in matches where !match.instrumental {
                if let expected = query.duration, let actual = match.duration, abs(actual - Double(expected)) > 3 { continue }
                guard let syncedLyrics = match.syncedLyrics else { continue }
                let lines = LRCLIBLRCParser.parse(syncedLyrics)
                if lines.isEmpty == false { return lines }
            }
            return nil
        } catch {
            return nil
        }
    }
}

nonisolated enum LRCLIBLRCParser {
    private static let timestampPattern = #"\[(\d{1,3}):(\d{2}(?:\.\d{1,3})?)\]"#

    private static let inlineTime = try! NSRegularExpression(pattern: #"<(\d{1,3}):(\d{2}(?:\.\d{1,3})?)>"#)

    private static func timedLine(_ raw: String, start: Double) -> SyncedLyricLine {
        let ns = raw as NSString
        let matches = inlineTime.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return SyncedLyricLine(timestamp: start, text: raw) }
        var text = ""
        var times: [Double] = []
        var cursor = 0
        var time = start
        func append(until end: Int) {
            let segment = ns.substring(with: NSRange(location: cursor, length: end - cursor))
            text += segment
            times.append(contentsOf: segment.filter { !$0.isWhitespace }.map { _ in time })
        }
        for match in matches {
            append(until: match.range.location)
            time = max(time, (Double(ns.substring(with: match.range(at: 1))) ?? 0) * 60
                       + (Double(ns.substring(with: match.range(at: 2))) ?? 0))
            cursor = NSMaxRange(match.range)
        }
        append(until: ns.length)
        return SyncedLyricLine(timestamp: start, text: text, glyphTimes: times, hasInlineTiming: Set(times).count > 1)
    }

    static func parse(_ source: String) -> [SyncedLyricLine] {
        guard let expression = try? NSRegularExpression(pattern: timestampPattern) else {
            return []
        }

        let offsetTag = source.range(of: #"(?i)\[offset:\s*[+-]?\d+\s*\]"#, options: .regularExpression)
        let milliseconds = offsetTag.flatMap { source[$0].range(of: #"[+-]?\d+"#, options: .regularExpression) }
            .flatMap { Double(source[$0]) } ?? 0
        let offset = milliseconds / 1000
        var parsed: [SyncedLyricLine] = []
        for rawLine in source.components(separatedBy: .newlines) {
            let range = NSRange(rawLine.startIndex..., in: rawLine)
            let matches = expression.matches(in: rawLine, range: range)
            guard matches.isEmpty == false else { continue }

            // In ESLRC the first cue starts the first syllable. Subsequent
            // bracketed cues start the next syllable or mark the line ending.
            if matches.count > 1, let first = matches.first,
               NSMaxRange(first.range) < matches[1].range.location {
                let ns = rawLine as NSString
                let body = ns.substring(from: NSMaxRange(first.range))
                let inline = expression.stringByReplacingMatches(in: body, range: NSRange(location: 0, length: (body as NSString).length), withTemplate: "<$1:$2>")
                let start = (Double(ns.substring(with: first.range(at: 1))) ?? 0) * 60 + (Double(ns.substring(with: first.range(at: 2))) ?? 0)
                let line = timedLine(inline, start: start)
                if !line.text.isEmpty { parsed.append(line) }
                continue
            }

            let lyricStart = matches.compactMap { Range($0.range, in: rawLine)?.upperBound }.max()
            guard let lyricStart else { continue }
            let text = String(rawLine[lyricStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.isEmpty == false else { continue }

            for match in matches {
                guard let minuteRange = Range(match.range(at: 1), in: rawLine),
                      let secondRange = Range(match.range(at: 2), in: rawLine),
                      let minutes = Double(rawLine[minuteRange]),
                      let seconds = Double(rawLine[secondRange]) else {
                    continue
                }
                parsed.append(
                    timedLine(text, start: minutes * 60 + seconds)
                )
            }
        }

        if offset != 0 {
            parsed = parsed.map { line in
                SyncedLyricLine(timestamp: line.timestamp - offset, text: line.text,
                                glyphTimes: line.glyphTimes.map { $0 - offset },
                                hasInlineTiming: line.hasInlineTiming)
            }
        }
        var ordered: [SyncedLyricLine] = parsed
            .sorted { lhs, rhs in
                if lhs.timestamp == rhs.timestamp {
                    return lhs.text < rhs.text
                }
                return lhs.timestamp < rhs.timestamp
            }
            .reduce(into: []) { result, line in
                guard result.last?.timestamp != line.timestamp || result.last?.text != line.text else {
                    return
                }
                result.append(line)
            }
        // Estimate pace from this recording's line intervals. A long instrumental
        // break should not stretch the last few words across the entire break.
        let weights = ordered.map { onsetWeights($0.text) }
        let units = weights.map { $0.reduce(0, +) }
        let rates = ordered.indices.dropLast().compactMap { index -> Double? in
            guard units[index] >= 2 else { return nil }
            let rate = (ordered[index + 1].timestamp - ordered[index].timestamp) / units[index]
            return (0.08...1.2).contains(rate) ? rate : nil
        }.sorted()
        let pace = rates.isEmpty ? 0.33 : rates[rates.count / 2]
        for index in ordered.indices {
            let line = ordered[index]
            let count = line.text.filter { !$0.isWhitespace }.count
            guard count > 0, line.glyphTimes.isEmpty else { continue }
            let start = line.glyphTimes.first ?? line.timestamp
            let nextStart = ordered.indices.contains(index + 1) ? ordered[index + 1].timestamp : nil
            let nearbyRates = (max(0, index - 2)..<min(ordered.count - 1, index + 3)).compactMap { neighbor -> Double? in
                guard neighbor != index, units[neighbor] >= 2 else { return nil }
                let rate = (ordered[neighbor + 1].timestamp - ordered[neighbor].timestamp) / units[neighbor]
                return (0.08...1.2).contains(rate) ? rate : nil
            }.sorted()
            let localPace = nearbyRates.count >= 2 ? nearbyRates[nearbyRates.count / 2] : pace
            let naturalDuration = max(0.4, units[index] * localPace)
            let interval = max(0, (nextStart ?? (start + naturalDuration)) - start)
            let duration = min(interval, naturalDuration * 1.45)
            var offset = 0.0
            ordered[index].glyphTimes = weights[index].map { weight in
                defer { offset += weight }
                return start + duration * offset / max(1, units[index])
            }
        }
        return ordered
    }
    // One entry per visible character. English words share an onset, and
    // approximate syllables determine the distance to the following word.
    private static func onsetWeights(_ text: String) -> [Double] {
        var weights: [Double] = []
        var word = ""
        func flush() {
            guard !word.isEmpty else { return }
            var spelling = word.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            if spelling.count > 3 && spelling.hasSuffix("e") && !spelling.hasSuffix("le") { spelling.removeLast() }
            var previousVowel = false, syllables = 0
            for letter in spelling {
                let vowel = "aeiouy".contains(letter)
                if vowel && !previousVowel { syllables += 1 }
                previousVowel = vowel
            }
            weights.append(contentsOf: repeatElement(0, count: word.count - 1))
            weights.append(Double(max(1, syllables)))
            word = ""
        }
        for ch in text {
            if ch.isASCII && ch.isLetter || (!word.isEmpty && (ch == "'" || ch == "’")) {
                word.append(ch)
            } else {
                flush()
                if !ch.isWhitespace { weights.append(ch.isPunctuation ? 0.12 : 1) }
            }
        }
        flush()
        return weights
    }

}
