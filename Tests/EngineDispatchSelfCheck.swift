import Foundation

enum AppInfo {
    static var versionTuple = (major: 26, minor: 6, patch: 1)
    static var osBuild = "fixture"
}
enum ProcessInfo {
    struct Info { var operatingSystemVersion: OperatingSystemVersion {
        let v = AppInfo.versionTuple
        return OperatingSystemVersion(majorVersion:v.major,minorVersion:v.minor,patchVersion:v.patch)
    } }
    static let processInfo = Info()
}
enum Calls {
    static let root = "/private/var/mobile/Containers/Data/Application/AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA"
    static let freshRoot = "/private/var/mobile/Containers/Data/Application/BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB"
    static var events: [String] = []
    static var mcmAvailable = true
    static var mcmRoot = root
    static var mcmLeaseActive = false
    static var cachedRootExists = false
    static var lsAvailable = true
    static func reset() {
        events = []; mcmAvailable = true; mcmRoot = root; mcmLeaseActive = false; cachedRootExists = false; lsAvailable = true
        UserDefaults.standard.removeObject(forKey:"novax.resolved_container.com.example.game")
        IOS27ContainerSession.root = nil
    }
}

// Existence is deliberately independent from activation: a sandbox may expose
// path metadata without granting the read/write access a transaction needs.
enum FileManager {
    struct Manager {
        func fileExists(atPath path: String) -> Bool {
            Calls.events.append("stat-cache")
            return Calls.cachedRootExists && path == Calls.root
        }
    }
    static let `default` = Manager()
}
enum IOS27ContainerSession {
    static var root: String?
    static func path(for bundleID: String) -> String? { Calls.events.append("prepared-root"); return root }
}
enum ContainerDiscoveryMerger { static func canonicalPath(_ path: String) -> String { path } }
enum PatchPathValidator { static func canonicalBundleIdentifier(_ id: String) throws -> String { id } }
enum PatchPackageError: Error { case targetAppUnavailable(String) }
enum WorseQueryError: Error { case unsupportedOS(String), appGroupUnavailable, preparationRequired }
enum WorseQueryHelper {
    static var isAvailable: Bool { ExploitSupportPolicy.currentSupportsWorseQuery }
    static func isScopeSupported(for path: String) -> Bool { true }
    static func withSandboxAccess<T>(for path: String, operation: () throws -> T) throws -> T { try operation() }
    static func acquireAccess(for path: String) throws -> Int64 { Calls.events.append("worse_query"); return 88 }
}
// hotd0g-only build: support is decided by the production policy, exactly like
// the real helper, so the self-check exercises the same version gate.
enum HotdogHelper {
    static var isOSSupported: Bool {
        let v = AppInfo.versionTuple
        return ExploitSupportPolicy.supportsHotdog(
            major: v.major, minor: v.minor, patch: v.patch, build: AppInfo.osBuild
        )
    }
    static func isScopeSupported(for path: String) -> Bool { true }
    static func acquireAccess(for path: String) throws -> Int64 { Calls.events.append("hotdog"); return 99 }
}
func MCMActivateContainerPath(_ cls: Int, _ id: String, _ group: Bool, _ error: inout NSString?) -> String? {
    precondition(cls == 2 && !group)
    Calls.events.append("MHA-C2")
    if Calls.mcmAvailable { Calls.mcmLeaseActive = true; return Calls.mcmRoot }
    return nil
}
func containerPathForBundleID(_ id: String) -> String? { Calls.events.append("LS"); return Calls.lsAvailable ? Calls.root : nil }
func bad_query(_ path: inout [Int8], _ extended: Bool, _ group: String?, _ create: Bool) -> Int64 {
    Calls.events.append("bad_query"); return 77
}
func log(_ text: String) {}

@main struct EngineDispatchSelfCheck {
    static func main() throws {
        let id = "com.example.game"

        // Every iOS release inside hotd0g's verified range must go through the
        // single direct preparation gate and then hand the write to hotd0g.
        // MHA-C2 / LaunchServices / bad_query / worse_query must stay untouched.
        for v in [(15,9,0,""),(16,0,0,""),(16,7,16,""),(17,7,9,""),(18,7,1,""),
                  (18,7,2,""),(26,0,0,""),(26,6,1,""),(26,7,2,""),(26,7,3,""),
                  (27,0,1,""),(27,2,0,"24B5099f"),(27,2,1,"24B119")] {
            AppInfo.versionTuple = (v.0,v.1,v.2); AppInfo.osBuild = v.3
            Calls.reset(); Calls.cachedRootExists = true
            UserDefaults.standard.set(Calls.root, forKey:"novax.resolved_container.\(id)")
            do {
                _ = try ContainerStore.resolveAppContainerForPatch(bundleID:id)
                preconditionFailure("preparation gate bypassed on iOS \(v.0).\(v.1).\(v.2)")
            } catch WorseQueryError.preparationRequired {}
            precondition(Calls.events == ["prepared-root"],
                         "cached UUID or native transport touched before the gate on iOS \(v.0).\(v.1).\(v.2): \(Calls.events)")
            IOS27ContainerSession.root = Calls.root
            let prepared = try ContainerStore.resolveAppContainerForPatch(bundleID:id)
            precondition(prepared == Calls.root && Calls.events == ["prepared-root","prepared-root"],
                         "prepared root not reused on iOS \(v.0).\(v.1).\(v.2): \(Calls.events)")
            precondition(ContainerStore.grantContainerAccess(prepared) == 99,
                         "hotd0g grant did not win on iOS \(v.0).\(v.1).\(v.2)")
            precondition(Calls.events.last == "hotdog", "grant did not route to hotd0g: \(Calls.events)")
            precondition(!Calls.events.contains("worse_query"), "worse_query was selected: \(Calls.events)")
            precondition(!Calls.events.contains("MHA-C2") && !Calls.events.contains("LS"),
                         "retired native transport was selected: \(Calls.events)")
            precondition(!Calls.events.contains("bad_query"), "bad_query was selected: \(Calls.events)")
        }

        // No hotd0g support means no provider at all. It must never fall back
        // to another engine and must never touch a native transport.
        for v in [(19,0,0,""),(25,0,0,""),(26,8,0,""),(27,3,0,""),(28,0,0,"")] {
            AppInfo.versionTuple = (v.0,v.1,v.2); AppInfo.osBuild = v.3
            Calls.reset(); Calls.cachedRootExists = true
            UserDefaults.standard.set(Calls.root, forKey:"novax.resolved_container.\(id)")
            precondition(ContainerStore.resolveAppContainerPath(bundleID:id) == nil,
                         "unsupported OS resolved a container: \(v.0).\(v.1).\(v.2)")
            do {
                _ = try ContainerStore.resolveAppContainerForPatch(bundleID:id)
                preconditionFailure("unsupported OS reached a provider: \(v.0).\(v.1).\(v.2)")
            } catch WorseQueryError.unsupportedOS {}
            precondition(ContainerStore.grantContainerAccess(Calls.root) == -1,
                         "unsupported OS invented a sandbox handle: \(v.0).\(v.1).\(v.2)")
            precondition(Calls.events.isEmpty, "unsupported OS touched native transport: \(Calls.events)")
        }

        Calls.reset()
        print("[PASS] hotd0g-only container resolver/grant dispatch: single preparation gate, hotd0g grant wins on every supported release, no fallback to 3105/worse_query/MHA/LaunchServices, unsupported releases stay inert")
    }
}
