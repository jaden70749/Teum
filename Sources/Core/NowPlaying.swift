import AppKit

// MARK: - 지금 재생 중인 음악 읽기
// Spotify, 브라우저의 YouTube Music, Apple Music 등 맥에서 재생 중인 것을 모두 읽는다.
// 최신 macOS는 일반 앱이 이 정보를 직접 읽지 못하게 해서, 맥에 들어 있는 osascript에게 대신 물어본다.

struct MediaSnapshot: Codable, Equatable, Sendable {
    var title: String?
    var artist: String?
    var duration: Double?
    var position: Double?
    var rate: Double?
    var app: String?
    var bundle: String?
}

enum NowPlayingReader {
    static let script = #"""
    function run() {
      $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
      const request = $.NSClassFromString('MRNowPlayingRequest');
      const attempt = (f) => { try { const v = ObjC.unwrap(f()); return v === undefined ? null : v; } catch (e) { return null; } };
      const text = (f) => { const v = attempt(f); return typeof v === 'string' && v.length ? v : null; };
      const number = (f) => { const v = attempt(f); return typeof v === 'number' && isFinite(v) ? v : null; };
      const info = (key) => () => request.localNowPlayingItem.nowPlayingInfo.valueForKey('kMRMediaRemoteNowPlayingInfo' + key);
      const client = () => request.localNowPlayingPlayerPath.client;

      const rate = number(info('PlaybackRate')) || 0;
      let position = number(() => request.localNowPlayingItem.metadata.calculatedPlaybackPosition);
      if (position === null) {
        position = number(info('ElapsedTime'));
        const stamp = attempt(info('Timestamp'));
        if (position !== null && stamp instanceof Date) position += (Date.now() - stamp.getTime()) / 1000 * rate;
      }
      return JSON.stringify({
        title: text(info('Title')), artist: text(info('Artist')),
        duration: number(info('Duration')), position: position, rate: rate,
        app: text(() => client().displayName),
        bundle: text(() => client().parentApplicationBundleIdentifier) || text(() => client().bundleIdentifier)
      });
    }
    """#

    static func read() -> MediaSnapshot? {
        guard let data = runScript(["-l", "JavaScript", "-e", script]),
              let snapshot = try? JSONDecoder().decode(MediaSnapshot.self, from: data),
              snapshot.title != nil else { return nil }
        return snapshot
    }

    @discardableResult
    static func runScript(_ arguments: [String], limit: Double = 4) -> Data? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        // 응답이 없으면 기다리다 포기한다
        DispatchQueue.global().asyncAfter(deadline: .now() + limit) {
            if process.isRunning { process.terminate() }
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }
}

// MARK: - 음악 조절 명령 보내기

enum MediaCommand: Int32 {
    case toggle = 2, next = 4, previous = 5

    var spotifyScript: String {
        switch self {
        case .toggle: return "playpause"
        case .next: return "next track"
        case .previous: return "previous track"
        }
    }
}

enum MediaRemote {
    private typealias SendFunction = @convention(c) (Int32, CFDictionary?) -> Bool
    private typealias SeekFunction = @convention(c) (Double) -> Void

    private static func function<T>(_ name: String, as type: T.Type) -> T? {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        guard let library = dlopen(path, RTLD_NOW), let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    static func send(_ command: MediaCommand) -> Bool {
        function("MRMediaRemoteSendCommand", as: SendFunction.self)?(command.rawValue, nil) ?? false
    }

    static func seek(to seconds: Double) {
        function("MRMediaRemoteSetElapsedTime", as: SeekFunction.self)?(seconds)
    }
}

// MARK: - 앨범 사진 찾기
// 재생 정보에는 사진이 빠져 있어서, 애플의 공개 음악 검색에서 제목으로 찾아온다.

struct SongSearch: Decodable, Sendable {
    struct Song: Decodable, Sendable {
        let trackName: String?
        let artistName: String?
        let artworkUrl100: String?
    }
    let results: [Song]

    // "제목 (Feat. 누구)" 같은 꼬리를 떼고 글자만 남겨서 비교한다
    static func simplify(_ text: String) -> String {
        let head = text.lowercased().split(whereSeparator: { "([|".contains($0) }).first.map(String.init) ?? text
        return String(head.filter { $0.isLetter || $0.isNumber })
    }

    func bestArtwork(title: String, artist: String) -> URL? {
        let wantedTitle = Self.simplify(title)
        let wantedArtist = Self.simplify(artist)
        guard !wantedTitle.isEmpty else { return nil }
        let matches = results.filter { song in
            let name = Self.simplify(song.trackName ?? "")
            return !name.isEmpty && (name.contains(wantedTitle) || wantedTitle.contains(name))
        }
        let sameArtist = matches.first { song in
            let name = Self.simplify(song.artistName ?? "")
            return !name.isEmpty && !wantedArtist.isEmpty && (name.contains(wantedArtist) || wantedArtist.contains(name))
        }
        guard let link = (sameArtist ?? matches.first)?.artworkUrl100 else { return nil }
        return URL(string: link.replacingOccurrences(of: "100x100", with: "400x400"))
    }

    static func findArtwork(title: String, artist: String, countries: [String] = ["KR", "US"],
                            completion: @escaping @Sendable (Data?) -> Void) {
        guard let country = countries.first else { return completion(nil) }
        var parts = URLComponents(string: "https://itunes.apple.com/search")
        parts?.queryItems = [
            URLQueryItem(name: "term", value: "\(title) \(artist)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "country", value: country),
        ]
        guard let url = parts?.url else { return completion(nil) }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data, let search = try? JSONDecoder().decode(SongSearch.self, from: data),
                  let artwork = search.bestArtwork(title: title, artist: artist) else {
                findArtwork(title: title, artist: artist, countries: Array(countries.dropFirst()), completion: completion)
                return
            }
            URLSession.shared.dataTask(with: artwork) { data, _, _ in completion(data) }.resume()
        }.resume()
    }
}

// MARK: - 음악 상태

@MainActor
final class MusicModel {
    private(set) var track: MediaSnapshot?
    private(set) var artwork: NSImage?
    private(set) var tint: NSColor = .white { didSet { Theme.albumTint = tint } }
    var onChange: (() -> Void)?
    var onNewSong: (() -> Void)?

    private var measuredAt = Date()
    private var lastPoll = Date.distantPast
    private var isPolling = false
    private var commandCount = 0
    private var artworkKey = ""
    private var lastTitle: String?
    private var hasPolled = false

    var isPlaying: Bool { (track?.rate ?? 0) > 0 }
    var duration: Double { track?.duration ?? 0 }
    var position: Double {
        let moved = isPlaying ? Date().timeIntervalSince(measuredAt) * (track?.rate ?? 1) : 0
        let now = max((track?.position ?? 0) + moved, 0)
        return duration > 0 ? min(now, duration) : now
    }
    var appURL: URL? {
        guard let bundle = track?.bundle else { return nil }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
    }

    func pollIfNeeded(every seconds: Double) {
        #if !DEMO
        if Date().timeIntervalSince(lastPoll) >= seconds { poll() }
        #endif
    }

    #if DEMO
    func pretend(_ snapshot: MediaSnapshot, _ image: NSImage, _ color: NSColor) {
        track = snapshot
        artwork = image
        tint = color
        onChange?()
    }
    #endif

    func poll() {
        guard !isPolling else { return }
        isPolling = true
        lastPoll = Date()
        let startedAt = commandCount
        DispatchQueue.global(qos: .userInitiated).async {
            let snapshot = NowPlayingReader.read()
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.isPolling = false
                // 읽는 사이에 버튼을 눌렀다면 예전 정보이므로 버린다
                guard startedAt == self.commandCount else { return self.poll() }
                guard Prefs[.music] else { return }
                let snapshot = Prefs.source.matches(snapshot?.bundle) ? snapshot : nil
                self.track = snapshot
                if let bundle = snapshot?.bundle { Prefs.store.set(bundle, forKey: "lastPlayer") }
                self.measuredAt = Date()
                self.updateArtwork()
                self.onChange?()
                if let title = snapshot?.title, title != self.lastTitle {
                    self.lastTitle = title
                    if self.hasPolled { self.onNewSong?() }     // 앱을 막 켰을 때는 알리지 않는다
                }
                self.hasPolled = true
            }
        }
    }

    func send(_ command: MediaCommand) {
        guard track != nil else { return }      // 들을 것이 없을 때 보내면 맥이 Apple Music을 켠다
        commandCount += 1
        if command == .toggle, track != nil {
            // 실제 결과를 기다리지 않고 화면부터 바꿔서 바로 반응하게 한다
            let now = position
            let newRate: Double = isPlaying ? 0 : 1
            track?.position = now
            track?.rate = newRate
            measuredAt = Date()
        }
        if !MediaRemote.send(command), track?.bundle == "com.spotify.client" {
            let script = "tell application \"Spotify\" to \(command.spotifyScript)"
            DispatchQueue.global().async { NowPlayingReader.runScript(["-e", script]) }
        }
        onChange?()
        pollSoon()
    }

    func seek(to seconds: Double) {
        commandCount += 1
        MediaRemote.seek(to: seconds)
        track?.position = seconds
        measuredAt = Date()
        onChange?()
        pollSoon()
    }

    private func pollSoon() {
        lastPoll = Date()
        for delay in [0.5, 1.3] {
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                self?.poll()
            }
        }
    }

    func clear() {
        track = nil
        updateArtwork()
    }

    // 설정에서 앨범 사진 찾기를 켜거나 껐을 때
    func reloadArtworkIfNeeded() {
        if artwork == nil || !Prefs[.artwork] { artworkKey = "" }
        updateArtwork()
    }

    private func updateArtwork() {
        guard Prefs[.artwork], let title = track?.title else {
            tint = .white
            artworkKey = ""
            artwork = nil
            return
        }
        let artist = track?.artist ?? ""
        let key = title + "\n" + artist
        guard key != artworkKey else { return }
        artworkKey = key
        artwork = nil
        tint = .white
        SongSearch.findArtwork(title: title, artist: artist) { data in
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.artworkKey == key, let data = data, let image = NSImage(data: data) else { return }
                self.artwork = image
                self.tint = vividColor(of: image)
                self.onChange?()
            }
        }
    }
}

// 앨범 사진에서 가장 선명한 색을 고른다
@MainActor
func vividColor(of image: NSImage) -> NSColor {
    let side = 12
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return .white }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: NSRect(x: 0, y: 0, width: CGFloat(side), height: CGFloat(side)))
    NSGraphicsContext.restoreGraphicsState()

    var best = NSColor.white
    var bestScore: CGFloat = 0.12
    for x in 0..<side {
        for y in 0..<side {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
            let score = color.saturationComponent * color.brightnessComponent
            if score > bestScore {
                bestScore = score
                best = NSColor(deviceHue: color.hueComponent, saturation: min(color.saturationComponent, 0.65),
                               brightness: max(color.brightnessComponent, 0.92), alpha: 1)
            }
        }
    }
    return best
}
