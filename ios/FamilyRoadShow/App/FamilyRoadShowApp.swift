import SwiftUI
import UIKit
import MLX

@main
struct FamilyRoadShowApp: App {
    @StateObject private var appState = SharedApp.appState
    @StateObject private var nav = SharedApp.nav
    @StateObject private var onboarding = SharedApp.onboarding
    @StateObject private var subscriptionManager = SharedApp.subscriptionManager
    /// iCloud Sync (Sync/CloudSyncManager.swift). One shared instance for the whole app: `AppState` tells it when the
    /// library changes, and Settings and My Stories show its status.
    @StateObject private var cloudSync = CloudSyncManager.shared
    /// The reader's own first name and selfie ("use yourself as the hero"), on this phone only. See `UserProfile`.
    @StateObject private var userProfile = UserProfile.shared
    /// Logged via `.onChange(of:)` below — added specifically to test
    /// whether Qwen's apparent "crash" during narration is actually the
    /// OS silently reclaiming the app for exceeding its background
    /// execution budget rather than a bug in how this app calls into
    /// Qwen. A background-task kill like that produces NO crash report
    /// at all — no .ips file, nothing in Settings > Analytics Data —
    /// which matches exactly what Matt already found when he looked.
    /// If `scenePhase_background` shows up in
    /// `Documents/DebugLogs/memory_metrics.csv` right around the last
    /// `qwen_generate_still_running_Ns` heartbeat before generation
    /// stops, that's the smoking gun: the screen locked (or the app was
    /// backgrounded) mid-generation, not a problem with the generation
    /// call itself.
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(appState)
                .environmentObject(nav)
                .environmentObject(onboarding)
                .environmentObject(subscriptionManager)
                .environmentObject(cloudSync)
                .environmentObject(userProfile)
                // Launch: sync with StoreKit and start listening for transaction updates for the life of the app.
                .task { await subscriptionManager.start() }
                // Launch: bring back Recently Deleted's expiry, then start iCloud Sync (if it is on).
                .task {
                    appState.purgeExpiredDeletedStories()
                    await cloudSync.start(appState: appState)
                }
                // Plan usage another device recorded (found through iCloud Sync) is applied to the plans here.
                .onReceive(NotificationCenter.default.publisher(for: .usageVaultMerged)) { _ in
                    subscriptionManager.applySyncedUsage()
                }
                .onAppear {
                    // `AppState` needs a back-reference to enforce plan
                    // limits in `createStory`/`changeFragment` without
                    // every call site threading a `SubscriptionManager`
                    // through manually — see `AppState.subscriptionManager`'s
                    // own doc comment.
                    appState.subscriptionManager = subscriptionManager
                    // Baseline memory reading for this launch, before any
                    // model has been loaded — see `MemoryMetricsLogger`.
                    MemoryMetricsLogger.log(event: "launch")
                    // Caps MLX's own GPU-side memory use for the rest of
                    // this process -- see `AppConfig.mlxGPUCacheLimitBytes`/
                    // `mlxGPUMemoryLimitBytes`'s own doc comment for what
                    // each one does and why this is worth trying. Applied
                    // here, once, as early as possible and before any
                    // narration/text-generation model has had a chance to
                    // load -- `GPU.set(...)` only bounds memory MLX
                    // allocates AFTER the call, so anything already loaded
                    // beforehand wouldn't be covered by it.
                    #if !targetEnvironment(simulator)
                    // Same reasoning as `MemoryMetricsLogger.log(event:)`'s
                    // own simulator guard: MLX is Apple-Silicon-GPU-only
                    // and merely touching its Metal-backed GPU/allocator
                    // APIs crashes outright in the iOS Simulator.
                    if let cacheLimitBytes = AppConfig.mlxGPUCacheLimitBytes {
                        // `GPU.set(cacheLimit:)` is deprecated in this
                        // project's pinned mlx-swift in favor of this
                        // settable property on `Memory` -- same type
                        // `MemoryMetricsLogger` already reads
                        // `activeMemory`/`cacheMemory`/`peakMemory`
                        // from, now also where the limits themselves
                        // live.
                        Memory.cacheLimit = cacheLimitBytes
                    }
                    if let memoryLimitBytes = AppConfig.mlxGPUMemoryLimitBytes {
                        // `GPU.set(memoryLimit:relaxed:)` -> `Memory.memoryLimit`,
                        // same deprecation.
                        Memory.memoryLimit = memoryLimitBytes
                    }
                    MemoryMetricsLogger.log(event: "gpu_limits_set cacheLimitMB=\(AppConfig.mlxGPUCacheLimitBytes.map { String(format: "%.1f", Double($0) / 1_048_576) } ?? "unset") memoryLimitMB=\(AppConfig.mlxGPUMemoryLimitBytes.map { String(format: "%.1f", Double($0) / 1_048_576) } ?? "unset")")
                    #endif
                    // Directly tests Matt's own read of the Qwen
                    // "bombed after 5 seconds" failure ("due to memory
                    // failure") -- our own CSV metrics are just this
                    // process's best-effort self-reported numbers, and
                    // didn't show distress in the run that prompted
                    // this (resident memory actually DROPPED at the
                    // last heartbeat before it stopped). This is the
                    // real thing: a system notification iOS posts
                    // before it starts reclaiming memory from this app,
                    // which would show up in
                    // `Documents/DebugLogs/memory_metrics.csv` as
                    // `memoryWarning` right before a failure if actual
                    // OS-level memory pressure (as opposed to something
                    // else entirely) is really what's ending generation
                    // early.
                    NotificationCenter.default.addObserver(
                        forName: UIApplication.didReceiveMemoryWarningNotification,
                        object: nil,
                        queue: .main
                    ) { _ in
                        MemoryMetricsLogger.log(event: "memoryWarning")
                    }
                }
        }
        .onChange(of: scenePhase) { _, newPhase in
            MemoryMetricsLogger.log(event: "scenePhase_\(newPhase)")
            // Every time the app comes back to the foreground: drop lapsed grants and re-ask StoreKit what is
            // active (renewals, refunds, subscriptions changed in the App Store's own Subscriptions screen).
            if newPhase == .active {
                Task { await subscriptionManager.refresh() }
                // Erases anything that has been in Recently Deleted for 7 days, and asks iCloud for news.
                cloudSync.appBecameActive()
            }
        }
    }
}
