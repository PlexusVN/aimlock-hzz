import Foundation

enum AppInfo {
    static let versionTuple = (major: 16, minor: 0, patch: 0)
    static let osBuild = "fixture"
}
enum WorseQueryHelper { static let isAvailable = false }
enum HotdogHelper { static let isOSSupported = false }

// hotd0g-only build: the compatibility surface is now a single provider.
// The legacy 3105 kernel route and the worse_query route stay declared for
// source compatibility but must never be selected on any OS or build.
@main struct IOSCompatibilitySelfCheck {
    static func main() {
        typealias Policy = ExploitSupportPolicy

        let retired = [(16,7,0),(17,0,0),(18,7,2),(26,6,1),(26,6,2),(26,7,2),
                       (26,7,3),(27,0,1),(27,1,0),(27,2,0),(27,2,1),(27,3,0)]
        for (major,minor,patch) in retired {
            precondition(!Policy.requiresWorseQueryPreparation(major:major,minor:minor,patch:patch,build:""),
                         "worse_query preparation is still required: \(major).\(minor).\(patch)")
            precondition(!Policy.supports3105(major:major,minor:minor,patch:patch,build:""),
                         "legacy 3105 route is still enabled: \(major).\(minor).\(patch)")
            precondition(!Policy.supportsWorseQuery(major:major,minor:minor,patch:patch,build:""),
                         "worse_query route is still enabled: \(major).\(minor).\(patch)")
            precondition(!Policy.supportsKernelExploit(major:major,minor:minor,patch:patch),
                         "kernel exploit is still attempted: \(major).\(minor).\(patch)")
        }

        // hotd0g's own verified range is the only thing that decides support.
        let range = [(15,9,0,true),(16,0,0,true),(16,7,0,true),(17,0,0,true),(18,7,1,true),
                     (18,7,2,true),(26,6,1,true),(26,6,2,true),(26,7,2,true),(26,7,3,true),
                     (27,0,0,true),(27,0,1,true),(27,1,0,true),(27,2,0,true),(27,2,1,true),
                     (19,0,0,false),(25,0,0,false),(26,8,0,false),(27,3,0,false),(28,0,0,false)]
        var comparisons = 0
        for (major,minor,patch,supported) in range {
            let expected: Policy.AccessProvider = supported ? .hotdog : .unsupported
            let expectedMode: Policy.StorageMode = supported ? .direct : .unsupported
            let expectedPairing: Policy.PairingMode = supported ? .none : .unavailable
            precondition(Policy.accessProvider(major:major,minor:minor,patch:patch,build:"") == expected,
                         "route changed: \(major).\(minor).\(patch)")
            precondition(Policy.storageMode(major:major,minor:minor,patch:patch,build:"") == expectedMode)
            precondition(Policy.pairingMode(major:major,minor:minor,patch:patch,build:"") == expectedPairing)
            for sandbox in [false, true] {
                for group in [false, true] {
                    precondition(Policy.runtimeStorageMode(major:major,minor:minor,patch:patch,build:"",
                        hasSandboxAccess:sandbox,worseQueryAvailable:group) == expectedMode,
                        "permission probe changed engine for \(major).\(minor).\(patch)")
                }
            }
            comparisons += 1
        }

        // A build string — present, missing or malformed — must never move the
        // route, and an App Group must never resurrect a retired engine.
        for build in ["", "Unknown", "unknown", "  ", "24A437", "24B5099f", "24C5049d"] {
            precondition(Policy.accessProvider(major:27,minor:0,patch:0,build:build) == .hotdog)
            precondition(Policy.accessProvider(major:26,minor:6,patch:2,build:build) == .hotdog)
            precondition(Policy.accessProvider(major:27,minor:2,patch:1,build:build) == .hotdog)
            precondition(Policy.accessProvider(major:26,minor:8,patch:0,build:build) == .unsupported)
        }
        for (major,minor,patch) in [(26,6,2),(27,2,0),(27,2,1)] {
            precondition(Policy.effectiveAccessProvider(major:major,minor:minor,patch:patch,build:"",
                worseQueryAvailable:true,hotdogAvailable:false) == .unsupported,
                "App Group resurrected a retired route: \(major).\(minor).\(patch)")
            precondition(Policy.effectiveAccessProvider(major:major,minor:minor,patch:patch,build:"",
                worseQueryAvailable:true,hotdogAvailable:true) == .hotdog,
                "hotd0g was not selected on \(major).\(minor).\(patch)")
        }
        print("[PASS] \(comparisons) OS/build checks: hotd0g is the only provider; 3105, worse_query and kernel routes are hard-wired off")
    }
}
