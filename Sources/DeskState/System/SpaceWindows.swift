import AppKit
import ApplicationServices

/// Finds an app's windows on Spaces that aren't showing.
///
/// `AXWindows` only lists windows on the Spaces currently on screen. Windows elsewhere can still be
/// reached by building their Accessibility element from a "remote token", as AltTab does. That goes
/// through private calls in HIServices and SkyLight, looked up at run time: if a macOS update removes
/// them, DeskState just goes back to the current Space's windows.
///
/// Windows are moved within their own Space. macOS 14.5 and later ignore requests to move a window
/// to another Space, so windows can't be sent back to the Space they were saved on.
@MainActor
enum SpaceWindows {
    /// Standard windows of `pid` on hidden Spaces, leaving out the windows in `known`.
    static func offSpaceWindows(pid: pid_t, known: Set<CGWindowID>) -> [AXWindow] {
        guard let api = API.shared else { return [] }
        var missing = candidates(pid: pid, known: known, api: api)
        guard !missing.isEmpty else { return [] }

        // Element ids are small numbers handed out per app; try them until every missing window
        // turns up, with a time limit so an app with many hidden helper windows can't stall us.
        var found: [AXWindow] = []
        let deadline = Date().addingTimeInterval(0.5)
        for elementID: UInt64 in 0..<2_000 where !missing.isEmpty && Date() < deadline {
            guard let element = api.element(pid: pid, elementID: elementID) else { continue }
            AXUIElementSetMessagingTimeout(element, 0.25)
            let window = AXWindow(element: element)
            guard let id = window.windowID, missing.contains(id), window.isStandard else { continue }
            missing.remove(id)
            found.append(window)
        }
        return found
    }

    /// The Spaces a window is on, or `nil` if this macOS doesn't let us ask.
    static func spaces(of window: CGWindowID) -> Set<Int>? {
        API.shared?.spaces(of: window)
    }

    /// The bundle id of the app owning each normal window on `space`.
    static func owners(onSpace space: Int) -> [String] {
        guard let api = API.shared,
              let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let number = info[kCGWindowNumber as String] as? Int,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  api.spaces(of: CGWindowID(number)).contains(space)
            else { return nil }
            return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        }
    }

    /// Ids of `pid`'s normal windows that sit only on Spaces not showing on any display.
    private static func candidates(pid: pid_t, known: Set<CGWindowID>, api: API) -> Set<CGWindowID> {
        guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let visibleSpaces = api.visibleSpaces()
        var ids: Set<CGWindowID> = []
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let number = info[kCGWindowNumber as String] as? Int
            else { continue }
            let id = CGWindowID(number)
            guard !known.contains(id) else { continue }
            let spaces = api.spaces(of: id)
            // No Space at all: a window the app keeps offscreen. On a showing Space but not in
            // AXWindows: a helper window. Neither is something to save.
            if !spaces.isEmpty, visibleSpaces.isDisjoint(with: spaces) { ids.insert(id) }
        }
        return ids
    }

    /// The private calls, or `nil` if this macOS doesn't have them.
    private struct API {
        private typealias MainConnection = @convention(c) () -> Int32
        private typealias CopyManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
        private typealias CopySpacesForWindows = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
        private typealias CreateWithRemoteToken = @convention(c) (CFData) -> Unmanaged<AXUIElement>?

        private let connection: Int32
        private let copyManagedDisplaySpaces: CopyManagedDisplaySpaces
        private let copySpacesForWindows: CopySpacesForWindows
        private let createWithRemoteToken: CreateWithRemoteToken

        static let shared = API()

        private init?() {
            guard let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
                  let main = dlsym(skyLight, "SLSMainConnectionID"),
                  let displaySpaces = dlsym(skyLight, "SLSCopyManagedDisplaySpaces"),
                  let windowSpaces = dlsym(skyLight, "SLSCopySpacesForWindows"),
                  let remoteToken = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementCreateWithRemoteToken")
            else { return nil }
            connection = unsafeBitCast(main, to: MainConnection.self)()
            copyManagedDisplaySpaces = unsafeBitCast(displaySpaces, to: CopyManagedDisplaySpaces.self)
            copySpacesForWindows = unsafeBitCast(windowSpaces, to: CopySpacesForWindows.self)
            createWithRemoteToken = unsafeBitCast(remoteToken, to: CreateWithRemoteToken.self)
        }

        /// The Space showing on each display right now.
        func visibleSpaces() -> Set<Int> {
            guard let displays = copyManagedDisplaySpaces(connection)?.takeRetainedValue() as? [[String: Any]] else { return [] }
            return Set(displays.compactMap { ($0["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int })
        }

        func spaces(of window: CGWindowID) -> Set<Int> {
            // 0x7: every kind of Space (current, other and full-screen).
            let ids = copySpacesForWindows(connection, 0x7, [window] as CFArray)?.takeRetainedValue() as? [Int]
            return Set(ids ?? [])
        }

        /// The token is the app's pid, a zero, the magic "coco", then the element id.
        func element(pid: pid_t, elementID: UInt64) -> AXUIElement? {
            var token = Data(count: 20)
            token.withUnsafeMutableBytes { bytes in
                bytes.storeBytes(of: pid, toByteOffset: 0, as: Int32.self)
                bytes.storeBytes(of: Int32(0), toByteOffset: 4, as: Int32.self)
                bytes.storeBytes(of: Int32(0x636F_636F), toByteOffset: 8, as: Int32.self)
                bytes.storeBytes(of: elementID, toByteOffset: 12, as: UInt64.self)
            }
            return createWithRemoteToken(token as CFData)?.takeRetainedValue()
        }
    }
}
