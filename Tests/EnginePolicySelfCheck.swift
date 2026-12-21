import Foundation

enum AppInfo {
    static let versionTuple = (major: 27, minor: 0, patch: 1)
    static let osBuild = "24A500"
}
enum WorseQueryHelper { static let isAvailable = false }
enum HotdogHelper { static let isOSSupported = false }

@main struct EnginePolicySelfCheck {
    static func main() {
        // hotd0g-only build: the matrix admits exactly two outcomes —
        // .hotdog inside hotd0g's verified range, .unsupported everywhere else.
        // The legacy 3105 and worse_query routes must never be selected.
        typealias P = ExploitSupportPolicy
        let cases: [(Int, Int, Int, String, P.AccessProvider)] = [
            (15,9,0,"",.hotdog), (16,0,0,"",.hotdog), (16,8,0,"",.hotdog),
            (17,0,0,"",.hotdog), (17,7,12,"",.hotdog), (17,8,0,"",.hotdog),
            (18,7,1,"",.hotdog), (18,7,2,"",.hotdog), (18,11,0,"",.hotdog),
            (19,0,0,"",.unsupported), (25,0,0,"",.unsupported),
            (26,0,0,"",.hotdog), (26,6,1,"",.hotdog), (26,6,2,"",.hotdog),
            (26,7,2,"",.hotdog), (26,7,3,"",.hotdog), (26,8,0,"",.unsupported),
            (27,0,0,"24A5355q",.hotdog), (27,0,0,"24A5370h",.hotdog),
            (27,0,0,"24A5380h",.hotdog), (27,0,0,"24A5390f",.hotdog),
            (27,0,0,"24A437",.hotdog), (27,0,1,"24A5355q",.hotdog),
            (27,0,1,"Unknown",.hotdog), (27,1,9,"",.hotdog),
            (27,2,0,"24B5099f",.hotdog), (27,2,0,"24B119",.hotdog),
            (27,2,1,"24B119",.hotdog), (27,3,0,"",.unsupported),
            (28,0,0,"",.unsupported), (26,-1,0,"",.unsupported), (18,7,-1,"",.unsupported)
        ]
        var checks = 0
        for (major,minor,patch,build,expected) in cases {
            let provider = P.accessProvider(major:major, minor:minor, patch:patch, build:build)
            precondition(provider == expected, "wrong route for \(major).\(minor).\(patch) \(build): \(provider)")
            // The retired routes must be unreachable in every case.
            precondition(provider != .legacy3105, "legacy 3105 route is retired: \(major).\(minor).\(patch) \(build)")
            precondition(provider != .worseQuery, "worse_query route is retired: \(major).\(minor).\(patch) \(build)")
            let expectedMode: P.StorageMode = expected == .unsupported ? .unsupported : .direct
            precondition(P.storageMode(major:major,minor:minor,patch:patch,build:build) == expectedMode)
            for sandbox in [false,true] { for group in [false,true] {
                precondition(P.runtimeStorageMode(major:major,minor:minor,patch:patch,build:build,
                    hasSandboxAccess:sandbox,worseQueryAvailable:group) == expectedMode)
                checks += 1
            } }
            // Both retired policies are hard-wired off.
            precondition(!P.supports3105(major:major,minor:minor,patch:patch,build:build))
            precondition(!P.supportsWorseQuery(major:major,minor:minor,patch:patch,build:build))
            precondition(!P.supportsKernelExploit(major:major,minor:minor,patch:patch))
            let pairing = P.pairingMode(major:major,minor:minor,patch:patch,build:build)
            precondition(pairing == (expected == .unsupported ? .unavailable : .none))
            checks += 8
        }
        for missing in ["", "Unknown", "unknown", "  "] {
            // A missing build string no longer matters: only hotd0g's own
            // version range decides.
            precondition(P.accessProvider(major:27,minor:0,patch:0,build:missing) == .hotdog)
            checks += 1
        }
        let hotdogFallbacks = [
            (15,8,8,""), (18,7,2,""), (26,6,2,""), (26,7,2,""), (26,7,3,""),
            (27,0,1,""), (27,2,0,""), (27,2,1,""), (27,3,0,"24C5049d")
        ]
        for (major,minor,patch,build) in hotdogFallbacks {
            precondition(P.effectiveAccessProvider(major:major,minor:minor,patch:patch,build:build,
                worseQueryAvailable:false,hotdogAvailable:true) == .hotdog)
            precondition(P.isRuntimeSupported(major:major,minor:minor,patch:patch,build:build,
                worseQueryAvailable:false,hotdogAvailable:true))
            precondition(!P.isRuntimeSupported(major:major,minor:minor,patch:patch,build:build,
                worseQueryAvailable:false,hotdogAvailable:false))
            // An App Group (worse_query) must not resurrect a route when
            // hotd0g itself is unavailable.
            precondition(P.effectiveAccessProvider(major:major,minor:minor,patch:patch,build:build,
                worseQueryAvailable:true,hotdogAvailable:false) == .unsupported)
            checks += 4
        }
        for (major,minor,patch,build) in [(27,2,1,"24B119"), (27,3,0,"24C5037i")] {
            precondition(P.effectiveAccessProvider(major:major,minor:minor,patch:patch,build:build,
                worseQueryAvailable:true,hotdogAvailable:false) == .unsupported)
            checks += 1
        }
        precondition(!P.supportsHotdog(major:27,minor:3,patch:0,build:"24C5048f"))
        checks += 1
        precondition(!P.supportsHotdog(major:28,minor:0,patch:0,build:""))
        checks += 1
        print("[PASS] hotd0g-only engine boundary matrix: \(checks) assertions")
    }
}
