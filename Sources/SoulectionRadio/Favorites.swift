import AVFoundation
import AVKit
import Foundation
import MediaPlayer
import SafariServices
import UIKit
import UniformTypeIdentifiers
import WebKit

/// A song saved from an episode's tracklist.
struct Favorite: Codable, Equatable, Sendable {
    /// Episode path plus start time, e.g. "/episodes/4516fb23-…#366".
    var id: String
    var song: String
    var artist: String
    /// Show name as the site shows it, e.g. "Show #739".
    var show: String
    /// Episode page path on radio.soulection.com.
    var episodeURL: String
    var cover: String
    /// Start of the song in the episode, in seconds.
    var start: Double
    /// Start of the next song (the end of this one), or nil for the episode's last song.
    var end: Double?
    /// When it was favorited, in milliseconds since 1970 (matches JavaScript's Date.now()).
    var favoritedAt: Double
}

extension Favorite {
    /// Lenient decoding: only `id` is required, so an entry with a missing or odd field
    /// (no cover, no timestamp) is still saved instead of being silently dropped.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        song = (try? c.decodeIfPresent(String.self, forKey: .song)) ?? ""
        artist = (try? c.decodeIfPresent(String.self, forKey: .artist)) ?? ""
        show = (try? c.decodeIfPresent(String.self, forKey: .show)) ?? ""
        episodeURL = (try? c.decodeIfPresent(String.self, forKey: .episodeURL)) ?? ""
        cover = (try? c.decodeIfPresent(String.self, forKey: .cover)) ?? ""
        start = (try? c.decodeIfPresent(Double.self, forKey: .start)) ?? 0
        end = (try? c.decodeIfPresent(Double.self, forKey: .end)) ?? nil
        favoritedAt = (try? c.decodeIfPresent(Double.self, forKey: .favoritedAt))
            ?? (Date().timeIntervalSince1970 * 1000).rounded()
    }
}

/// A show you were in the middle of (Continue listening): where you were, out of how long.
struct ContinueEntry: Codable, Equatable, Sendable {
    var path: String
    var show: String
    var cover: String
    var t: Double
    var d: Double
    /// When it was last played (milliseconds since 1970).
    var at: Double

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        path = try c.decode(String.self, forKey: .path)
        show = (try? c.decodeIfPresent(String.self, forKey: .show)) ?? ""
        cover = (try? c.decodeIfPresent(String.self, forKey: .cover)) ?? ""
        t = (try? c.decodeIfPresent(Double.self, forKey: .t)) ?? 0
        d = (try? c.decodeIfPresent(Double.self, forKey: .d)) ?? 0
        at = (try? c.decodeIfPresent(Double.self, forKey: .at)) ?? 0
    }
}

/// The file written by Export and read by Import.
struct FavoritesBackup: Codable {
    var app = "SoulectionRadio"
    var version = 1
    var exportedAt: Date
    var favorites: [Favorite]
    /// Listening history (newest last). Missing in backups made before history existed.
    var history: [Favorite]?
    /// Continue listening. Missing in backups made before it was saved.
    var continueListening: [ContinueEntry]?
}

/// Favorites live in the app's UserDefaults rather than the website's storage, so
/// clearing website data doesn't lose them. Export/Import covers deleting the app.
@MainActor
final class FavoritesStore {
    private static let key = "Favorites.v1"
    private static let sinceBackupKey = "Favorites.addedSinceBackup"
    private static let historyKey = "History.v1"
    private static let continueKey = "Continue.v1"
    /// Keep this many shows in Continue listening.
    static let continueLimit = 6
    /// Keep this many songs in the listening history.
    static let historyLimit = 500
    /// Remind to back up after this many new favorites since the last export.
    static let backupReminderEvery = 4

    private let defaults: UserDefaults
    private(set) var favorites: [Favorite]
    /// Songs listened to, oldest first. `favoritedAt` holds when it was played.
    private(set) var history: [Favorite]
    /// Continue listening, newest first.
    private(set) var continueList: [ContinueEntry]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([Favorite].self, from: data) {
            favorites = saved
        } else {
            favorites = []
        }
        if let data = defaults.data(forKey: Self.historyKey),
           let saved = try? JSONDecoder().decode([Favorite].self, from: data) {
            history = saved
        } else {
            history = []
        }
        if let data = defaults.data(forKey: Self.continueKey),
           let saved = try? JSONDecoder().decode([ContinueEntry].self, from: data) {
            continueList = saved
        } else {
            continueList = []
        }
    }

    /// Replaces Continue listening with the page's list. Returns whether it changed.
    func setContinue(_ list: [ContinueEntry]) -> Bool {
        let trimmed = Array(list.prefix(Self.continueLimit))
        guard trimmed != continueList else { return false }
        continueList = trimmed
        saveContinue()
        return true
    }

    /// Adds Continue listening from a backup: for a show in both, the more recent spot wins.
    func mergeContinue(_ incoming: [ContinueEntry]) {
        var byPath = [String: ContinueEntry]()
        for entry in continueList + incoming {
            if let existing = byPath[entry.path], existing.at >= entry.at { continue }
            byPath[entry.path] = entry
        }
        continueList = Array(byPath.values.sorted { $0.at > $1.at }.prefix(Self.continueLimit))
        saveContinue()
    }

    func continueJSON() -> String {
        guard let data = try? JSONEncoder().encode(continueList) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private func saveContinue() {
        if let data = try? JSONEncoder().encode(continueList) {
            defaults.set(data, forKey: Self.continueKey)
        }
    }

    /// Records a song as just played: moves it to the newest spot instead of duplicating it.
    func recordPlay(_ entry: Favorite) {
        var played = entry
        played.favoritedAt = (Date().timeIntervalSince1970 * 1000).rounded()
        history.removeAll { $0.id == played.id }
        history.append(played)
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        saveHistory()
    }

    func removeFromHistory(id: String) {
        history.removeAll { $0.id == id }
        saveHistory()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }

    /// Adds history from a backup, keeping the latest play of each song. Returns how many songs were new.
    func mergeHistory(_ incoming: [Favorite]) -> Int {
        var byId = Dictionary(history.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.favoritedAt >= b.favoritedAt ? a : b })
        var added = 0
        for entry in incoming {
            if let existing = byId[entry.id] {
                if entry.favoritedAt > existing.favoritedAt { byId[entry.id] = entry }
            } else {
                byId[entry.id] = entry
                added += 1
            }
        }
        history = byId.values.sorted { $0.favoritedAt < $1.favoritedAt }
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        saveHistory()
        return added
    }

    func historyJSON() -> String {
        guard let data = try? JSONEncoder().encode(history) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    /// New favorites since the last export (or since the last reminder was dismissed).
    var addedSinceBackup: Int {
        get { defaults.integer(forKey: Self.sinceBackupKey) }
        set { defaults.set(newValue, forKey: Self.sinceBackupKey) }
    }

    var backupDue: Bool {
        !favorites.isEmpty && addedSinceBackup >= Self.backupReminderEvery
    }

    /// Adds the song, or removes it if it's already a favorite.
    func toggle(_ favorite: Favorite) {
        if let index = favorites.firstIndex(where: { $0.id == favorite.id }) {
            favorites.remove(at: index)
        } else {
            var added = favorite
            added.favoritedAt = (Date().timeIntervalSince1970 * 1000).rounded()
            favorites.append(added)
            addedSinceBackup += 1
        }
        save()
    }

    func remove(id: String) {
        favorites.removeAll { $0.id == id }
        save()
    }

    /// Adds favorites from a backup that aren't already saved. Returns how many were added.
    func merge(_ incoming: [Favorite]) -> Int {
        var known = Set(favorites.map(\.id))
        var added = 0
        for favorite in incoming where !known.contains(favorite.id) {
            favorites.append(favorite)
            known.insert(favorite.id)
            added += 1
        }
        if added > 0 { save() }
        return added
    }

    func json() -> String {
        guard let data = try? JSONEncoder().encode(favorites) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The backup file's contents: favorites, history and Continue listening.
    func backupData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(FavoritesBackup(exportedAt: Date(), favorites: favorites, history: history, continueListening: continueList))
    }

    var isEmpty: Bool { favorites.isEmpty && history.isEmpty }

    /// Writes a backup file to the temporary folder for sharing.
    func writeBackup() throws -> URL {
        let data = try backupData()
        let day = Date().formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Soulection Favorites \(day).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Reads a backup file: the Export format, or a plain list of favorites.
    static func readBackup(_ data: Data) -> (favorites: [Favorite], history: [Favorite], continueListening: [ContinueEntry])? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let backup = try? decoder.decode(FavoritesBackup.self, from: data) {
            return (backup.favorites, backup.history ?? [], backup.continueListening ?? [])
        }
        if let list = try? decoder.decode([Favorite].self, from: data) { return (list, [], []) }
        return nil
    }

    private func save() {
        if let data = try? JSONEncoder().encode(favorites) {
            defaults.set(data, forKey: Self.key)
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Self.historyKey)
        }
    }
}

/// Receives favorites messages from FavoritesScript and sends the updated list back.
///
/// Page → app: `webkit.messageHandlers.soulectionFavorites.postMessage({op, ...})` with
/// op "get", "toggle" (with `favorite`), "remove" (with `id`), "export", "import",
/// "backupLater" (dismiss the backup reminder until the next few favorites),
/// "played" (with `favorite`: a song listened to), "historyRemove" (with `id`) or
/// "historyClear", "continue" (with `list`: Continue listening), "sleepStart" (with `seconds`), "sleepCancel", "sleepFade" (with
/// `seconds`), "sleepNow" or
/// "airplay" (show the AirPlay picker), "goBack" / "goForward" (the app's Back and Forward buttons),
/// "backupCreate" (turn on auto-backup: save the backup file somewhere), "restoreBackup"
/// (pick a backup file: restore it and keep backing up to it), "restoreDismissed", "welcomeSeen",
/// "notifyPermission" (ask once for new-show notifications),
/// "share" (with `text`, `url`), "findSong" (with `service` "spotify" or "apple", `song`, `artist`),
/// "blendOut" (with `seconds`: dip the volume before a switch to another show) or
/// "blendIn" (bring it back up).
/// Anything else ("get") just sends the list back.
/// App → page: `window.__soulectionFavorites.receive([...], {backupDue, history})` and
/// `window.__soulectionFavorites.toast(text)`.
@MainActor
final class FavoritesBridge: NSObject, WKScriptMessageHandler, UIDocumentPickerDelegate {
    static let name = "soulectionFavorites"

    let store = FavoritesStore()
    weak var webView: WKWebView?

    // MARK: Phone calls and other interruptions
    //
    // iOS pauses the music when a call comes in. When the call ends (or is declined), the
    // page starts it again if it was playing before. The app remembers that itself (the page
    // can be asleep by the time the call ends), keeps itself awake for a while during the
    // call, and if iOS never says the call ended (it often doesn't for a long call), it
    // carries on when you come back to the app (within half an hour).
    override init() {
        super.init()
        writeLocalBackupInBackground() // so the copy on this iPhone is there from the start
        NotificationCenter.default.addObserver(
            self, selector: #selector(audioInterrupted(_:)),
            name: AVAudioSession.interruptionNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(cameBack),
            name: UIApplication.didBecomeActiveNotification, object: nil
        )
    }

    /// When the music was playing as a call began (cleared once it's carried on).
    private var playingBeforeCall: Date?
    private var callTask: UIBackgroundTaskIdentifier = .invalid

    @objc nonisolated private func audioInterrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        let began = type == .began
        let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
        Task { @MainActor [weak self] in self?.handleInterruption(began: began, shouldResume: shouldResume) }
    }

    private func handleInterruption(began: Bool, shouldResume: Bool) {
        if began {
            // Stay awake for as long as iOS allows, so a short or declined call carries on.
            if callTask == .invalid {
                callTask = UIApplication.shared.beginBackgroundTask(withName: "call") { [weak self] in
                    MainActor.assumeIsolated { self?.endCallTask() }
                }
            }
            webView?.evaluateJavaScript(
                "window.__soulectionFavorites && window.__soulectionFavorites.interrupted ? window.__soulectionFavorites.interrupted(true) : false"
            ) { [weak self] result, _ in
                MainActor.assumeIsolated {
                    if (result as? Bool) == true { self?.playingBeforeCall = Date() }
                }
            }
            return
        }
        defer { endCallTask() }
        // Another app started its own audio (no "should resume"): leave it.
        guard shouldResume else { playingBeforeCall = nil; return }
        resumeAfterCall()
    }

    @objc private func cameBack() {
        guard let since = playingBeforeCall else { return }
        if Date().timeIntervalSince(since) > 30 * 60 { playingBeforeCall = nil; return }
        resumeAfterCall()
    }

    private func resumeAfterCall() {
        guard playingBeforeCall != nil else { return }
        playingBeforeCall = nil
        try? AVAudioSession.sharedInstance().setActive(true)
        webView?.evaluateJavaScript(
            "window.__soulectionFavorites && window.__soulectionFavorites.resumeAfterCall && window.__soulectionFavorites.resumeAfterCall();",
            completionHandler: nil
        )
    }

    private func endCallTask() {
        guard callTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(callTask)
        callTask = .invalid
    }
    /// Sleep timer for fixed durations. It runs in the app (not the web page), so it
    /// keeps counting while the screen is locked and audio plays in the background.
    private var sleepTimer: Timer?

    // MARK: Auto-backup
    //
    // Turn on, Reconnect and restore all pick the backup's folder (ideally in iCloud Drive).
    // The app keeps a pass to that folder and keeps "Soulection Radio Backup.json" in it up to
    // date after every change; a backup already there is read first, so its songs come back.
    // The file lives outside the app, so deleting the app doesn't touch it. A pass to a folder
    // survives iCloud replacing the file, so it stays connected between launches; only a new
    // build (signed again, a "new app" to iOS) needs one Reconnect. Backups set up before 5.4
    // (a pass to the file itself) keep working until the next Reconnect moves them over.
    private static let fileKey = "Backup.fileBookmark"
    /// The backup folder (5.4 on): a pass to the folder keeps working when iCloud replaces the
    /// file in it, so backup stays connected every time the app opens (a pass to the file
    /// itself broke after each Replace).
    private static let folderKey = "Backup.folderBookmark"
    private static let lastSavedKey = "Backup.lastSaved"
    /// Where the backup file is (folder path and file name), so the app can still say so,
    /// and open the picker right there, if iOS stops honouring the saved link after an update.
    private static let folderPathKey = "Backup.folderPath"
    private static let fileNameKey = "Backup.fileName"
    private static let restoreOfferedKey = "Backup.restoreOffered"
    // Set when "Don't show again" is ticked on the welcome screen. (A new key, so the
    // screen comes back for anyone who dismissed the earlier show-once version.)
    private static let welcomeSeenKey = "App.welcomeHidden"
    static let autoBackupFileName = "Soulection Radio Backup.json"
    /// Any file can be picked: a backup saved through "Save to Files" isn't always tagged as
    /// JSON by iOS (it then shows greyed out). The contents are checked after picking.
    private static let backupTypes: [UTType] = [.json, .text, .data, .item]
    private var autoBackupTask: Task<Void, Never>?

    private var autoBackupError = false
    private enum PickerPurpose { case importFile, saveBackup, restoreBackup, reconnect, pickFolder }
    private var pickerPurpose: PickerPurpose = .importFile

    /// The backup file as iOS handed it over this session. Used when the saved bookmark
    /// can't be read back yet (right after saving, iCloud may still be moving the file).
    private var liveBackupURL: URL?

    /// Auto-backup is on (a backup file was chosen).
    private var autoBackupIsOn: Bool {
        UserDefaults.standard.data(forKey: Self.folderKey) != nil || UserDefaults.standard.data(forKey: Self.fileKey) != nil
    }

    private var backupFileName: String { UserDefaults.standard.string(forKey: Self.fileNameKey) ?? Self.autoBackupFileName }

    /// Where backup writes: the file, and what iOS granted access to (the folder, or for a
    /// backup set up before 5.4, the file itself).
    private func backupTarget() -> (file: URL, scope: URL)? {
        if let data = UserDefaults.standard.data(forKey: Self.folderKey) {
            var stale = false
            do {
                let folder = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
                if stale {
                    let accessing = folder.startAccessingSecurityScopedResource()
                    if let fresh = try? folder.bookmarkData() { UserDefaults.standard.set(fresh, forKey: Self.folderKey) }
                    if accessing { folder.stopAccessingSecurityScopedResource() }
                }
                bookmarkFailure = nil
                return (folder.appendingPathComponent(backupFileName), folder)
            } catch {
                let e = error as NSError
                bookmarkFailure = "\(e.localizedDescription) (\(e.domain) \(e.code))"
                return nil
            }
        }
        guard let file = backupFile() else { return nil }
        return (file, file)
    }

    /// Reconnect / turn on / restore: pick the folder the backup is in (or should go in).
    private func pickBackupFolder() {
        guard let presenter = presenter() else { return }
        pickerPurpose = .pickFolder
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = self
        picker.allowsMultipleSelection = false
        if let path = UserDefaults.standard.string(forKey: Self.folderPathKey) {
            picker.directoryURL = URL(fileURLWithPath: path, isDirectory: true)
        }
        presenter.present(picker, animated: true)
    }

    /// The folder was picked: keep a pass to it, bring back the songs from a backup already
    /// in it, then keep that file up to date. An existing backup that can't be read yet (still
    /// downloading from iCloud) is never written over.
    private func usePickedFolder(_ folder: URL) {
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? folder.bookmarkData() else {
            toast("Your iPhone won't let the app use that folder. Try another one (iCloud Drive is best).")
            return
        }
        // Which file: the one used before, else the usual name, else any backup file in there.
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        func present(_ name: String) -> Bool { names.contains(name) || names.contains(".\(name).icloud") }
        var name = backupFileName
        if !present(name) {
            if present(Self.autoBackupFileName) {
                name = Self.autoBackupFileName
            } else if let other = names.map({ $0.hasPrefix(".") && $0.hasSuffix(".icloud") ? String($0.dropFirst().dropLast(7)) : $0 })
                .first(where: { $0.hasPrefix("Soulection Radio Backup") && $0.hasSuffix(".json") }) {
                name = other
            }
        }
        let file = folder.appendingPathComponent(name)
        var restored = 0
        if present(name) {
            guard let incoming = readBackup(at: file, scope: folder) else {
                toast("Found \(name) but couldn't read it yet (it may still be downloading from iCloud). Try again in a moment.")
                return
            }
            restored = store.merge(incoming.favorites) + (incoming.history.isEmpty ? 0 : store.mergeHistory(incoming.history))
            if !incoming.continueListening.isEmpty { store.mergeContinue(incoming.continueListening) }
        }
        UserDefaults.standard.set(bookmark, forKey: Self.folderKey)
        UserDefaults.standard.set(folder.path, forKey: Self.folderPathKey)
        UserDefaults.standard.set(name, forKey: Self.fileNameKey)
        UserDefaults.standard.set(true, forKey: Self.restoreOfferedKey)
        UserDefaults.standard.removeObject(forKey: Self.fileKey) // the old pass to the file
        liveBackupURL = nil
        let ok = writeAutoBackup()
        send()
        let place = folder.lastPathComponent
        let n = restored == 1 ? "1 song" : "\(restored) songs"
        if ok {
            toast(restored > 0 ? "Backup on in \(place). \(n) from the backup added." : "Backup on: saving to \(place).")
        } else {
            toast("Backup couldn't save in \(place). (" + (lastWriteFailure ?? "No reason given") + ")")
        }
    }

    /// Why the bookmark couldn't be read back, in iOS's words.
    private var bookmarkFailure: String?

    private func backupFile() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: Self.fileKey) else { return nil }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            if stale, let fresh = try? url.bookmarkData() { UserDefaults.standard.set(fresh, forKey: Self.fileKey) }
            bookmarkFailure = nil
            return url
        } catch {
            let e = error as NSError
            bookmarkFailure = "\(e.localizedDescription) (\(e.domain) \(e.code))"
            if let live = liveBackupURL { refreshBookmark(from: live) }
            return liveBackupURL
        }
    }

    /// Saves a new bookmark for the file, if iOS can make one that reads back.
    @discardableResult
    private func refreshBookmark(from url: URL) -> Bool {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData() else { return false }
        var stale = false
        guard (try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)) != nil else { return false }
        UserDefaults.standard.set(bookmark, forKey: Self.fileKey)
        return true
    }

    /// Tries the bookmark again a few times after iCloud has settled.
    /// Makes the bookmark again a few times after iCloud has settled. Right after saving
    /// (and Replace), iCloud swaps the file and re-uploads it, and a bookmark made before that
    /// can stop working once the app is closed, so it's renewed even when the first one worked.
    private func retryBookmark(_ url: URL) {
        Task { @MainActor [weak self] in
            for delay in [3, 10, 30, 60] {
                try? await Task.sleep(for: .seconds(delay))
                guard let self, self.liveBackupURL == url else { return }
                self.refreshBookmark(from: url)
            }
        }
    }

    /// The copy on this iPhone: in the app's own folder, shown in the Files app under
    /// On My iPhone → Soulection. The app can always write there (no link to lose, nothing to
    /// reconnect), and it survives updates; it goes if the app is deleted, which is what the
    /// iCloud Drive copy is for.
    static var localBackupURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(autoBackupFileName)
    }
    private func writeLocalBackupInBackground() {
        guard let url = Self.localBackupURL, let payload = try? store.backupData() else { return }
        Task.detached(priority: .utility) { try? payload.write(to: url, options: .atomic) }
    }

    /// Rewrites the backup files a moment after the last change.
    private func scheduleAutoBackup() {
        autoBackupTask?.cancel()
        autoBackupTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.writeLocalBackupInBackground()
            if self.autoBackupIsOn { self.writeAutoBackupInBackground() }
        }
    }

    /// Why the last auto-backup write failed, in iOS's words (shown to the user).
    private var lastWriteFailure: String?

    @discardableResult
    private func writeAutoBackup() -> Bool {
        writeLocalBackupInBackground()
        guard let target = backupTarget(), let payload = try? store.backupData() else {
            autoBackupError = autoBackupIsOn
            lastWriteFailure = "The app lost track of the backup folder" + (bookmarkFailure.map { ": " + $0 } ?? "")
            return false
        }
        return finishWrite(Self.performWrite(file: target.file, scope: target.scope, payload: payload))
    }

    /// The automatic backup after each change runs off the main thread: writing to iCloud
    /// Drive can take a moment, and on the main thread that froze the app (felt as lag,
    /// e.g. in Mixtape, where every song is a change).
    private func writeAutoBackupInBackground() {
        guard let target = backupTarget(), let payload = try? store.backupData() else {
            writeAutoBackup()
            return
        }
        Task { [weak self] in
            let failure = await Task.detached(priority: .utility) {
                FavoritesBridge.performWrite(file: target.file, scope: target.scope, payload: payload)
            }.value
            self?.finishWrite(failure)
        }
    }

    /// Records how a write went. Returns true when it worked.
    @discardableResult
    private func finishWrite(_ failure: String?) -> Bool {
        lastWriteFailure = failure
        autoBackupError = failure != nil
        if failure == nil {
            UserDefaults.standard.set(Date().timeIntervalSince1970 * 1000, forKey: Self.lastSavedKey)
            store.addedSinceBackup = 0
        }
        return failure == nil
    }

    /// Writes the backup into the file itself. Returns why it failed, or nil when it worked.
    /// (iOS grants access to this one file, not its folder, so an atomic write, a temporary
    /// file next to it then a swap, isn't allowed.)
    nonisolated private static func performWrite(file: URL, scope: URL, payload: Data) -> String? {
        let accessing = scope.startAccessingSecurityScopedResource()
        defer { if accessing { scope.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: file, options: [], error: &coordinationError) { url in
            do { try payload.write(to: url) } catch { writeError = error }
        }
        // If the iCloud-aware write fails, try a plain one before giving up.
        if coordinationError != nil || writeError != nil {
            do {
                try payload.write(to: file)
                return nil
            } catch {
                writeError = writeError ?? error
            }
        }
        guard let failure = (writeError as NSError?) ?? coordinationError else { return nil }
        return "\(failure.localizedDescription) (\(failure.domain) \(failure.code))"
    }

    private func autoBackupStatusJSON() -> String {
        let file = backupTarget()?.file
        let on = autoBackupIsOn
        // Backup stays on through an app update. If iOS won't let the app reach the file any
        // more (the update came with a new signature), it's "paused": one pick reconnects it.
        let reconnect = on && (file == nil || autoBackupError)
        var status: [String: Any] = ["on": on, "error": autoBackupError, "reconnect": reconnect]
        let folderPath = UserDefaults.standard.string(forKey: Self.folderPathKey)
        if let file {
            status["folder"] = file.deletingLastPathComponent().lastPathComponent
        } else if let folderPath {
            status["folder"] = URL(fileURLWithPath: folderPath).lastPathComponent
        }
        if let name = UserDefaults.standard.string(forKey: Self.fileNameKey) { status["file"] = name }
        if reconnect, let why = (file == nil ? bookmarkFailure : nil) ?? lastWriteFailure { status["why"] = why }
        if reconnect { retryReconnect() }
        let last = UserDefaults.standard.double(forKey: Self.lastSavedKey)
        if last > 0 { status["lastSaved"] = last }
        status["restoreOffer"] = store.isEmpty && !UserDefaults.standard.bool(forKey: Self.restoreOfferedKey)
        guard let data = try? JSONSerialization.data(withJSONObject: status) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// "Turn on": Save to Files with the current backup; the saved file is then kept up to date.
    /// The file is moved (not copied) to where the user saves it, which lets the app keep
    /// writing to it without a second "pick the file" step.
    private func saveBackupToFiles() {
        guard let presenter = presenter() else { return }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(Self.autoBackupFileName)
        do {
            try store.backupData().write(to: temp, options: .atomic)
        } catch {
            toast("Couldn't create the backup file.")
            return
        }
        pickerPurpose = .saveBackup
        let picker = UIDocumentPickerViewController(forExporting: [temp], asCopy: false)
        picker.delegate = self
        presenter.present(picker, animated: true)
    }

    /// Right after launch iCloud may not be ready: try reaching the file a few more times
    /// before asking. If it works, backup simply carries on.
    private var reconnectRetrying = false
    private func retryReconnect() {
        guard !reconnectRetrying else { return }
        reconnectRetrying = true
        Task { @MainActor [weak self] in
            for delay in [1, 3, 8] {
                try? await Task.sleep(for: .seconds(delay))
                guard let self else { return }
                if self.backupTarget() != nil, self.writeAutoBackup() {
                    self.send()
                    return
                }
            }
        }
    }

    /// Remembers the file so it can be rewritten later. Returns false if iOS won't allow it.
    private func rememberBackupFile(_ url: URL) -> Bool {
        liveBackupURL = url
        UserDefaults.standard.set(url.deletingLastPathComponent().path, forKey: Self.folderPathKey)
        UserDefaults.standard.set(url.lastPathComponent, forKey: Self.fileNameKey)
        UserDefaults.standard.set(true, forKey: Self.restoreOfferedKey)
        // No bookmark that reads back yet: keep using the file from this session (a
        // placeholder keeps auto-backup marked as on). Either way it's renewed shortly.
        if !refreshBookmark(from: url) { UserDefaults.standard.set(Data([0]), forKey: Self.fileKey) }
        retryBookmark(url)
        return true
    }

    private func readBackup(at url: URL, scope: URL? = nil) -> (favorites: [Favorite], history: [Favorite], continueListening: [ContinueEntry])? {
        let access = scope ?? url
        let accessing = access.startAccessingSecurityScopedResource()
        defer { if accessing { access.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
            data = try? Data(contentsOf: readURL)
        }
        guard let data else { return nil }
        return FavoritesStore.readBackup(data)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        switch pickerPurpose {
        case .saveBackup: toast(autoBackupIsOn ? "Backup is still paused. Tap Reconnect in Likes when you're ready." : "Auto-backup wasn't turned on.")
        case .restoreBackup: toast("Nothing restored.")
        case .reconnect: toast("Backup is still paused. Tap Reconnect in Likes when you're ready.")
        case .pickFolder: toast(autoBackupIsOn ? "Backup is still paused. It asks again next time you open the app." : "Backup wasn't turned on.")
        case .importFile: break
        }
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        // Only the Soulection page itself may read or change favorites.
        let host = message.frameInfo.securityOrigin.host.lowercased()
        guard message.frameInfo.isMainFrame,
              host == "soulection.com" || host.hasSuffix(".soulection.com"),
              let body = message.body as? [String: Any],
              let op = body["op"] as? String
        else { return }
        if let view = message.webView { webView = view }

        switch op {
        case "toggle":
            guard let raw = body["favorite"],
                  JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let favorite = try? JSONDecoder().decode(Favorite.self, from: data)
            else { return }
            store.toggle(favorite)
        case "remove":
            guard let id = body["id"] as? String else { return }
            store.remove(id: id)
        case "backupLater":
            store.addedSinceBackup = 0
        case "played":
            // Always reply with what's actually stored, so the page never shows a song
            // that wasn't saved.
            if let raw = body["favorite"],
               JSONSerialization.isValidJSONObject(raw),
               let data = try? JSONSerialization.data(withJSONObject: raw),
               let entry = try? JSONDecoder().decode(Favorite.self, from: data) {
                store.recordPlay(entry)
            }
        case "historyRemove":
            guard let id = body["id"] as? String else { return }
            store.removeFromHistory(id: id)
        case "historyClear":
            store.clearHistory()
        case "continue":
            // Continue listening changed on the page: keep it for backups. Nothing to send back.
            guard let raw = body["list"],
                  JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let list = try? JSONDecoder().decode([ContinueEntry].self, from: data)
            else { return }
            if store.setContinue(list) { scheduleAutoBackup() }
            return
        case "sleepStart":
            guard let seconds = body["seconds"] as? Double, seconds > 0 else { return }
            startSleepTimer(seconds: seconds)
            return
        case "backupCreate", "restoreBackup", "backupReconnect":
            // One way for all three: pick the backup's folder.
            pickBackupFolder()
            return
        case "restoreDismissed":
            UserDefaults.standard.set(true, forKey: Self.restoreOfferedKey)
        case "welcomeSeen":
            UserDefaults.standard.set(true, forKey: Self.welcomeSeenKey)
        case "goBack":
            // The app's Back button: the same page history as swiping from the left edge.
            if let view = message.webView, view.canGoBack { view.goBack() }
            return
        case "goForward":
            // The app's Forward button: the same page history as swiping from the right edge.
            if let view = message.webView, view.canGoForward { view.goForward() }
            return
        case "backState":
            // The page changed address without a full load (the site moves between its pages
            // in place, and iOS doesn't always report that): tell the page whether Back works.
            if let view = message.webView {
                view.evaluateJavaScript("window.__soulectionFavorites && window.__soulectionFavorites.canGoBack && window.__soulectionFavorites.canGoBack(\(view.canGoBack), \(view.canGoForward));")
            }
            return
        case "airplay":
            showAirPlayPicker()
            return
        case "notifyPermission":
            NewShows.shared.askPermissionOnce()
            return
        case "share":
            shareSong(text: body["text"] as? String ?? "", link: body["url"] as? String)
            return
        case "findSong":
            // Opens a song in Spotify or Apple Music (the app if it's installed).
            let song = (body["song"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let artist = (body["artist"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !song.isEmpty || !artist.isEmpty else { return }
            switch body["service"] as? String {
            case "spotify": openInSpotify(song: song, artist: artist)
            case "apple": openInAppleMusic(song: song, artist: artist)
            default: break
            }
            return
        case "sleepCancel":
            sleepTimer?.invalidate()
            sleepTimer = nil
            cancelFade(restore: true)
            return
        case "sleepFade":
            // "End of song" / "End of show": the page asks for a fade over the last seconds.
            guard let seconds = body["seconds"] as? Double, seconds > 0 else { return }
            startFade(over: seconds)
            return
        case "blendOut":
            // A switch to another show is coming: dip the volume over its last seconds.
            let seconds = (body["seconds"] as? Double) ?? 3
            blendOut(over: min(max(seconds, 0.5), 4))
            return
        case "blendIn":
            blendIn()
            return
        case "sleepNow":
            // "End of song" / "End of show" are watched by the page; it asks us to stop.
            sleepTimer?.invalidate()
            sleepTimer = nil
            pauseAndRestoreVolume()
            return
        case "export":
            exportFavorites()
            return
        case "import":
            importFavorites()
            return
        default:
            break
        }
        if ["toggle", "remove", "played", "historyRemove", "historyClear"].contains(op) { scheduleAutoBackup() }
        send()
    }

    /// AirPlay: an invisible system route picker, tapped for the user.
    private lazy var routePicker: AVRoutePickerView = {
        let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        picker.alpha = 0.011
        picker.isUserInteractionEnabled = false
        return picker
    }()

    private func showAirPlayPicker() {
        guard let view = webView else { return }
        if routePicker.superview == nil { view.addSubview(routePicker) }
        for case let button as UIButton in routePicker.subviews {
            button.sendActions(for: .touchUpInside)
        }
    }

    private func startSleepTimer(seconds: Double) {
        sleepTimer?.invalidate()
        cancelFade(restore: true)
        // The timer fires when the fade should begin; the fade then pauses at the end.
        let fade = min(Self.fadeLength, seconds)
        let fadeAt = seconds - fade
        sleepTimer = Timer.scheduledTimer(withTimeInterval: max(0.05, fadeAt), repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.startFade(over: fade, then: { [weak self] in self?.sleepTimerFired() })
            }
        }
    }

    // MARK: Sleep fade
    //
    // The audio plays inside the web page's SoundCloud player, whose volume can't be set,
    // so the fade lowers the phone's own volume (through a hidden system volume slider),
    // pauses, then puts the volume back.
    static let fadeLength: Double = 30
    private var fadeTask: Task<Void, Never>?
    private var volumeBeforeFade: Float?
    private lazy var volumeView: MPVolumeView = {
        // Inside the screen (iOS only treats it as "the app's own volume control", and so
        // hides its volume pill, when it's on screen), but 1 point and nearly see-through.
        let view = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.alpha = 0.011
        view.isUserInteractionEnabled = false
        return view
    }()

    private func volumeSlider() -> UISlider? {
        if volumeView.superview == nil, let host = webView { host.addSubview(volumeView) }
        return volumeView.subviews.compactMap { $0 as? UISlider }.first
    }

    private func setSystemVolume(_ value: Float) {
        guard let slider = volumeSlider() else { return }
        slider.value = value
        slider.sendActions(for: .valueChanged)
    }

    private func startFade(over seconds: Double, then done: (@MainActor @Sendable () -> Void)? = nil) {
        cancelFade(restore: false)
        let start = volumeBeforeFade ?? AVAudioSession.sharedInstance().outputVolume
        volumeBeforeFade = start
        _ = volumeSlider() // attach the hidden slider early so it's ready
        let began = Date()
        fadeTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100)) // small steps: smooth to the ear
                guard let self, !Task.isCancelled else { return }
                let progress = min(1, Date().timeIntervalSince(began) / max(seconds, 0.1))
                // Ease out so the drop feels even to the ear.
                let level = Float(1 - progress)
                self.setSystemVolume(start * level * level)
                if progress >= 1 {
                    self.fadeTask = nil
                    if let done { done() } else { self.pauseAndRestoreVolume() }
                    return
                }
            }
        }
    }

    private func cancelFade(restore: Bool) {
        fadeTask?.cancel()
        fadeTask = nil
        if restore, let volume = volumeBeforeFade {
            setSystemVolume(volume)
            volumeBeforeFade = nil
        }
    }

    // MARK: Blend between shows
    //
    // Only one player can play at a time, so two songs can't overlap. Instead, a switch to
    // another show dips the phone's volume over the old song's last seconds, the new song
    // starts while it's low, and the volume comes back up. Only while the app is open on
    // screen: there the hidden volume slider keeps iOS's volume bar from showing (with the
    // app in the background, iOS would show the bar over whatever app is open).
    private static let blendFloor: Float = 0.15  // dips to 15% of your volume, never silent
    private static let blendInLength: Double = 3
    private static let blendHoldLimit: Double = 12 // brought back up anyway after this
    private var blendTask: Task<Void, Never>?
    private var volumeBeforeBlend: Float?
    private var blendObserverAdded = false

    private func blendOut(over seconds: Double) {
        guard UIApplication.shared.applicationState == .active,
              fadeTask == nil, volumeBeforeFade == nil, // the sleep timer's fade comes first
              volumeBeforeBlend == nil
        else { return }
        addBlendObserver()
        let start = AVAudioSession.sharedInstance().outputVolume
        guard start > 0.02, volumeSlider() != nil else { return }
        volumeBeforeBlend = start
        let floor = start * Self.blendFloor
        runBlend(from: start, to: floor, over: seconds) { [weak self] in
            // Hold it low until the new song is playing (the page says so), but not forever.
            guard let self else { return }
            self.blendTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(Self.blendHoldLimit))
                guard let self, !Task.isCancelled else { return }
                self.blendTask = nil
                self.blendIn()
            }
        }
    }

    private func blendIn() {
        guard let target = volumeBeforeBlend else { return }
        blendTask?.cancel()
        blendTask = nil
        guard UIApplication.shared.applicationState == .active else {
            volumeBeforeBlend = nil
            return
        }
        let from = AVAudioSession.sharedInstance().outputVolume
        runBlend(from: from, to: target, over: Self.blendInLength) { [weak self] in
            self?.volumeBeforeBlend = nil
        }
    }

    /// Slides the volume between two levels. If you change the volume yourself meanwhile,
    /// it stops and keeps yours.
    private func runBlend(from: Float, to: Float, over seconds: Double, then done: @escaping @MainActor () -> Void) {
        blendTask?.cancel()
        let began = Date()
        let goingUp = to > from
        blendTask = Task { @MainActor [weak self] in
            var lastSet = from
            var recent: [Float] = [from] // the last few levels set (iOS reports the volume a bit late)
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled else { return }
                let now = AVAudioSession.sharedInstance().outputVolume
                // Moving against the fade by more than a little = your volume buttons.
                let userMoved = goingUp ? now < (recent.min() ?? lastSet) - 0.05 : now > (recent.max() ?? lastSet) + 0.05
                if userMoved {
                    self.blendTask = nil
                    self.volumeBeforeBlend = nil // keep yours
                    return
                }
                if UIApplication.shared.applicationState != .active {
                    // Leaving the app: straight back to your volume while still on screen.
                    if let volume = self.volumeBeforeBlend { self.setSystemVolume(volume) }
                    self.blendTask = nil
                    self.volumeBeforeBlend = nil
                    return
                }
                let progress = Float(min(1, Date().timeIntervalSince(began) / max(seconds, 0.1)))
                // Ease in-out so the change feels even to the ear.
                let eased = progress * progress * (3 - 2 * progress)
                lastSet = from + (to - from) * eased
                recent.append(lastSet)
                if recent.count > 5 { recent.removeFirst() }
                self.setSystemVolume(lastSet)
                if progress >= 1 {
                    self.blendTask = nil
                    done()
                    return
                }
            }
        }
    }

    /// Leaving the app mid-blend: put the volume straight back while the app is still on
    /// screen (so iOS shows no volume bar).
    private func addBlendObserver() {
        guard !blendObserverAdded else { return }
        blendObserverAdded = true
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let volume = self.volumeBeforeBlend else { return }
                self.blendTask?.cancel()
                self.blendTask = nil
                self.volumeBeforeBlend = nil
                self.setSystemVolume(volume)
            }
        }
    }

    /// Pauses, then puts the phone's volume back once it's quiet.
    private func pauseAndRestoreVolume() {
        fadeTask?.cancel()
        fadeTask = nil
        webView?.pauseAllMediaPlayback(completionHandler: nil)
        guard let volume = volumeBeforeFade else { return }
        volumeBeforeFade = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.setSystemVolume(volume)
        }
    }

    private func sleepTimerFired() {
        sleepTimer = nil
        pauseAndRestoreVolume()
        webView?.evaluateJavaScript(
            "window.__soulectionFavorites && window.__soulectionFavorites.sleepFired && window.__soulectionFavorites.sleepFired();",
            completionHandler: nil
        )
    }

    private func send() {
        let due = store.backupDue ? "true" : "false"
        // The welcome screen shows on each launch until "Don't show again" is ticked
        // (stored in the app, not the website).
        let welcome = UserDefaults.standard.bool(forKey: Self.welcomeSeenKey) ? "false" : "true"
        let build = (try? JSONEncoder().encode(BuildInfo.label)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        webView?.evaluateJavaScript(
            "window.__soulectionFavorites && window.__soulectionFavorites.receive(\(store.json()), {backupDue: \(due), history: \(store.historyJSON()), continueListening: \(store.continueJSON()), autoBackup: \(autoBackupStatusJSON()), welcome: \(welcome), build: \(build), newShowCheck: \(NewShows.lastCheckJSON())});",
            completionHandler: nil
        )
    }

    private func noteSaveBackBackup(restored: Int, reason: String? = nil) {
        let why = (try? JSONEncoder().encode(reason ?? "")).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        webView?.evaluateJavaScript(
            "window.__soulectionFavorites && window.__soulectionFavorites.pickSavedFile && window.__soulectionFavorites.pickSavedFile(\(restored), \(why));",
            completionHandler: nil
        )
    }

    private func toast(_ text: String) {
        guard let data = try? JSONEncoder().encode(text) else { return }
        let literal = String(decoding: data, as: UTF8.self)
        webView?.evaluateJavaScript(
            "window.__soulectionFavorites && window.__soulectionFavorites.toast && window.__soulectionFavorites.toast(\(literal));",
            completionHandler: nil
        )
    }

    /// The view controller to present from: the top-most one over the web view.
    private func presenter() -> UIViewController? {
        var top = webView?.window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    // MARK: Spotify and Apple Music

    private static func encoded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }

    /// Spotify's own app link opens its search for the song; their web search link doesn't
    /// (the app just opens). Without the app, the web search.
    private func openInSpotify(song: String, artist: String) {
        let query = Self.encoded([song, artist].filter { !$0.isEmpty }.joined(separator: " "))
        let web = URL(string: "https://open.spotify.com/search/" + query)
        guard let app = URL(string: "spotify:search:" + query) else { return }
        UIApplication.shared.open(app) { opened in
            if !opened, let web { UIApplication.shared.open(web) }
        }
    }

    /// The Music app can't open to a search, so look the song up in Apple's public catalog
    /// (the iTunes Search API: only the song and artist are sent) and open that exact song,
    /// but only when both the title and the artist really match. Otherwise (or with no
    /// connection) Apple Music's search for it shows in a sheet inside the app.
    private func openInAppleMusic(song: String, artist: String) {
        let terms = [song, artist].filter { !$0.isEmpty }.joined(separator: " ")
        let country = (Locale.current.region?.identifier ?? "US").lowercased()
        let search = URL(string: "https://music.apple.com/\(country)/search?term=" + Self.encoded(terms))
        guard let lookup = URL(string: "https://itunes.apple.com/search?media=music&entity=song&limit=25&country=\(country)&term=" + Self.encoded(terms))
        else { return }
        Task { @MainActor in
            var exact: URL?
            if let (data, _) = try? await URLSession.shared.data(from: lookup),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]] {
                let pick = results.first {
                    Self.sameSong(($0["trackName"] as? String) ?? "", song) &&
                        Self.sameArtist(($0["artistName"] as? String) ?? "", artist)
                }
                if let raw = pick?["trackViewUrl"] as? String, let url = URL(string: raw),
                   url.scheme == "https", url.host?.hasSuffix("apple.com") == true {
                    exact = url
                }
            }
            if let exact {
                _ = await UIApplication.shared.open(exact)
            } else if let search {
                self.showInSheet(search)
            }
        }
    }

    /// Lowercase, no accents or punctuation, single spaces.
    private static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let kept = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// The title without bracketed extras ("(Remix)", "[feat. ...]") and "feat." parts.
    private static func coreTitle(_ text: String) -> String {
        var t = text.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?i)\s+(feat\.?|ft\.?|featuring)\s+.*$"#, with: "", options: .regularExpression)
        return plain(t)
    }

    private static func sameSong(_ found: String, _ wanted: String) -> Bool {
        let a = coreTitle(found), b = coreTitle(wanted)
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a == b || a.hasPrefix(b + " ") || b.hasPrefix(a + " ")
    }

    /// Any of the site's artists ("Konshens x Musiq Soulchild") in Apple's artist name.
    private static func sameArtist(_ found: String, _ wanted: String) -> Bool {
        let have = " " + plain(found) + " "
        let names = wanted.components(separatedBy: CharacterSet(charactersIn: ",&+/"))
            .flatMap { $0.components(separatedBy: " x ") }
            .flatMap { $0.components(separatedBy: " X ") }
            .map { plain($0.replacingOccurrences(of: #"(?i)\b(feat\.?|ft\.?|featuring|and|with)\b"#, with: " ", options: .regularExpression)) }
            .filter { $0.count >= 2 }
        return names.contains { have.contains(" " + $0 + " ") }
    }

    /// A web page in a sheet over the app (Safari's own viewer).
    private func showInSheet(_ url: URL) {
        guard let presenter = presenter() else { return }
        let sheet = SFSafariViewController(url: url)
        sheet.preferredControlTintColor = .white
        sheet.preferredBarTintColor = UIColor(white: 0.1, alpha: 1)
        sheet.dismissButtonStyle = .close
        presenter.present(sheet, animated: true)
    }

    // MARK: Share

    private func shareSong(text: String, link: String?) {
        guard let presenter = presenter() else { return }
        var items: [Any] = [text]
        if let link, let url = URL(string: link), let host = url.host,
           url.scheme == "https", host == "soulection.com" || host.hasSuffix(".soulection.com") {
            items.append(url)
        }
        let share = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = share.popoverPresentationController, let view = webView {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
        }
        presenter.present(share, animated: true)
    }

    // MARK: Export

    private func exportFavorites() {
        guard !store.favorites.isEmpty || !store.history.isEmpty else {
            toast("Nothing to export yet.")
            return
        }
        guard let url = try? store.writeBackup(), let presenter = presenter() else {
            toast("Couldn't create the backup file.")
            return
        }
        let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = share.popoverPresentationController, let view = webView {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
        }
        share.completionWithItemsHandler = { [weak self] _, completed, _, _ in
            Task { @MainActor in
                guard let self else { return }
                if completed {
                    self.store.addedSinceBackup = 0
                    self.toast("Your Likes and History are backed up.")
                }
                self.send()
            }
        }
        presenter.present(share, animated: true)
    }

    // MARK: Import

    private func importFavorites() { pickBackupFile(for: .importFile, asCopy: true) }

    /// Shows the file picker for one backup file (the result arrives in `documentPicker`).
    private func pickBackupFile(for purpose: PickerPurpose, asCopy: Bool, startIn folder: URL? = nil) {
        guard let presenter = presenter() else { return }
        pickerPurpose = purpose
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: Self.backupTypes, asCopy: asCopy)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        if let folder { picker.directoryURL = folder }
        presenter.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        switch pickerPurpose {
        case .pickFolder:
            usePickedFolder(url)
            return
        case .saveBackup:
            // Saved (moved) to the user's chosen spot: remember it and keep it up to date.
            guard rememberBackupFile(url) else {
                send()
                toast("Saved. But your iPhone won't let the app update that file.")
                return
            }
            let ok = writeAutoBackup()
            send()
            let place = url.deletingLastPathComponent().lastPathComponent
            if ok {
                toast("Auto-backup on: saving to \(place).")
            } else {
                toast("Auto-backup couldn't save to that file. (" + (lastWriteFailure ?? "No reason given") + ")")
            }
            return
        case .restoreBackup, .reconnect:
            let reconnecting = pickerPurpose == .reconnect
            guard let incoming = readBackup(at: url) else {
                toast("That file isn't a Soulection Radio backup, or it couldn't be opened. If it's in iCloud Drive, wait a moment for it to download and try again.")
                return
            }
            let restored = store.merge(incoming.favorites) + (incoming.history.isEmpty ? 0 : store.mergeHistory(incoming.history))
            if !incoming.continueListening.isEmpty { store.mergeContinue(incoming.continueListening) }
            UserDefaults.standard.set(true, forKey: Self.restoreOfferedKey)
            // Keep backing up to this same file.
            let previousFile = UserDefaults.standard.data(forKey: Self.fileKey)
            if !reconnecting, rememberBackupFile(url), writeAutoBackup() {
                send()
                let n = restored == 1 ? "1 song" : "\(restored) songs"
                if reconnecting {
                    toast(restored > 0 ? "Backup is back on. \(n) from the file added." : "Backup is back on.")
                } else {
                    toast(restored > 0 ? "Restored \(n). Backup is on." : "Your songs are all here. Backup is on.")
                }
                return
            }
            // iOS won't let the app write to it (or it's a reconnect, read as a copy): save it
            // back once instead.
            let why = reconnecting ? nil : lastWriteFailure
            if let previousFile { UserDefaults.standard.set(previousFile, forKey: Self.fileKey) } else { UserDefaults.standard.removeObject(forKey: Self.fileKey) }
            liveBackupURL = nil
            autoBackupError = false
            send()
            noteSaveBackBackup(restored: restored, reason: why)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(1500)) // let the picker close first
                self?.saveBackupToFiles()
            }
            return
        case .importFile:
            break
        }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let incoming = FavoritesStore.readBackup(data)
        else {
            toast("That file isn't a Soulection Radio backup.")
            return
        }
        let added = store.merge(incoming.favorites)
        let addedHistory = incoming.history.isEmpty ? 0 : store.mergeHistory(incoming.history)
        if !incoming.continueListening.isEmpty { store.mergeContinue(incoming.continueListening) }
        UserDefaults.standard.set(true, forKey: Self.restoreOfferedKey)
        scheduleAutoBackup()
        send()
        var parts: [String] = []
        if added > 0 { parts.append(added == 1 ? "1 favorite" : "\(added) favorites") }
        if addedHistory > 0 { parts.append(addedHistory == 1 ? "1 history song" : "\(addedHistory) history songs") }
        toast(parts.isEmpty ? "Everything in that backup is already saved." : "Imported " + parts.joined(separator: " and ") + ".")
    }
}
