/// Compiles `.mlpackage` files, optionally keeping the compiled bundles across launches.
///
/// `MLModel.compileModel` writes into a temporary directory the system may
/// reclaim, so a compile that is not moved somewhere durable is paid again on
/// every launch. On iPadOS that is the whole model set: compiling this
/// pipeline's packages takes minutes, and the botnet worker is unreachable for
/// all of it (`botnet/apps/ios-worker`, `KokoroNativeRuntime.swift`).
///
/// The cache is opt-in: a nil directory compiles into a temporary directory
/// every time, which is the historical behaviour. The caller owns the
/// directory's identity and should derive it from the model set's digest,
/// since a cached bundle is keyed only by its package's file name and cannot
/// tell a stale compile from a current one.

import CoreML
import Foundation

enum CompiledModelCache {
    /// Loads `package`, reusing a cached compile when `cache` is set.
    ///
    /// A cached bundle that fails to load is deleted and recompiled rather
    /// than thrown: the common causes (an interrupted move, an OS upgrade that
    /// changed the compiled format) are all repaired by compiling again.
    static func load(package: URL, configuration: MLModelConfiguration, cache: URL?) throws -> MLModel {
        let started = CFAbsoluteTimeGetCurrent()
        let name = package.lastPathComponent
        let units = KokoroPipelineDiagnostics.describe(configuration.computeUnits)
        guard let cache else {
            let model = try MLModel(contentsOf: MLModel.compileModel(at: package), configuration: configuration)
            KokoroPipelineDiagnostics.report("model file \(name) compiled with no cache (\(units)) in \(KokoroPipelineDiagnostics.seconds(since: started))")
            return model
        }
        let cached = cachedURL(for: package, in: cache)
        var cachedCopyFailed = false
        if FileManager.default.fileExists(atPath: cached.path) {
            if let model = try? MLModel(contentsOf: cached, configuration: configuration) {
                KokoroPipelineDiagnostics.report("model file \(name) loaded from the compiled cache (\(units)) in \(KokoroPipelineDiagnostics.seconds(since: started))")
                return model
            }
            cachedCopyFailed = true
            try? FileManager.default.removeItem(at: cached)
        }
        let model = try MLModel(contentsOf: compile(package, into: cache), configuration: configuration)
        KokoroPipelineDiagnostics.report("model file \(name) COMPILED (\(cachedCopyFailed ? "the cached copy would not open" : "not in the cache")) (\(units)) in \(KokoroPipelineDiagnostics.seconds(since: started))")
        return model
    }

    /// The compiled bundle for `package`: the cached one when present, else a fresh compile.
    ///
    /// For callers that open the bundle themselves (a multifunction package is
    /// opened once and then loaded function by function). `isUsable` rejects a
    /// cached bundle that no longer opens, which is then recompiled.
    static func compiledURL(for package: URL, cache: URL?, isUsable: (URL) -> Bool) throws -> URL {
        let started = CFAbsoluteTimeGetCurrent()
        let name = package.lastPathComponent
        guard let cache else {
            let url = try MLModel.compileModel(at: package)
            KokoroPipelineDiagnostics.report("model package \(name) compiled with no cache in \(KokoroPipelineDiagnostics.seconds(since: started))")
            return url
        }
        let cached = cachedURL(for: package, in: cache)
        var cachedCopyFailed = false
        if FileManager.default.fileExists(atPath: cached.path) {
            if isUsable(cached) {
                KokoroPipelineDiagnostics.report("model package \(name) found in the compiled cache in \(KokoroPipelineDiagnostics.seconds(since: started))")
                return cached
            }
            cachedCopyFailed = true
            try? FileManager.default.removeItem(at: cached)
        }
        let url = try compile(package, into: cache)
        KokoroPipelineDiagnostics.report("model package \(name) COMPILED (\(cachedCopyFailed ? "the cached copy would not open" : "not in the cache")) in \(KokoroPipelineDiagnostics.seconds(since: started))")
        return url
    }

    private static func cachedURL(for package: URL, in cache: URL) -> URL {
        cache.appendingPathComponent(package.deletingPathExtension().lastPathComponent)
            .appendingPathExtension("mlmodelc")
    }

    /// Compiles `package` and moves the bundle into `cache`. A cache that
    /// cannot be written is a slow pipeline, not a broken one: the temporary
    /// compile is returned and the next launch retries the move.
    private static func compile(_ package: URL, into cache: URL) throws -> URL {
        let compiled = try MLModel.compileModel(at: package)
        let cached = cachedURL(for: package, in: cache)
        do {
            try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: cached)
            try FileManager.default.moveItem(at: compiled, to: cached)
            return cached
        } catch {
            return compiled
        }
    }
}
