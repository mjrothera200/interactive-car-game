import CoreML
import Foundation
import Darwin

// Extra diagnostics for the narration speed investigation (other/narration-speed-investigation-v1.md, Nov 16, 2026).
// Everything here prints through `audioTimingLog`, so it is silent unless `AppConfig.logAudioTimings` is on and the build
// is a DEBUG build. Nothing here changes how narration works.

/// A one-line hook for the vendored pipeline files (`KokoroPipeline` folder), which do not know about the app's logging.
enum KokoroPipelineDiagnostics {
    static func report(_ message: @autoclosure () -> String) {
        audioTimingLog(message())
    }

    static func seconds(since start: Double) -> String {
        String(format: "%.2f s", CFAbsoluteTimeGetCurrent() - start)
    }

    static func describe(_ units: MLComputeUnits) -> String {
        switch units {
        case .cpuOnly: return "CPU only"
        case .cpuAndGPU: return "CPU and GPU"
        case .cpuAndNeuralEngine: return "CPU and Neural Engine"
        case .all: return "all"
        @unknown default: return "other"
        }
    }
}

/// The conditions of a run: the things that can multiply GPU time without any change to the code.
enum AudioTimingDiagnostics {
    static func logEnvironment(_ reason: String) {
        audioTimingLog("run conditions (\(reason)): \(environmentLine())")
    }

    static func environmentLine() -> String {
        let info = ProcessInfo.processInfo
        #if DEBUG
        let build = "Debug build (Swift not optimized)"
        #else
        let build = "Release build"
        #endif
        let metal = info.environment
            .filter { $0.key.hasPrefix("MTL") || $0.key.hasPrefix("METAL") }
            .map { "\($0.key)=\($0.value)" }
            .sorted()
        let metalText = metal.isEmpty ? "none" : metal.joined(separator: ", ")
        let memoryGB = String(format: "%.1f", Double(info.physicalMemory) / 1_073_741_824)
        return "\(deviceModel()), \(memoryGB) GB, \(info.operatingSystemVersionString); \(build); debugger attached: \(isDebuggerAttached() ? "yes" : "no"); Metal validation settings: \(metalText); Low Power Mode: \(info.isLowPowerModeEnabled ? "ON" : "off"); thermal state: \(thermalName(info.thermalState))"
    }

    static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "SERIOUS"
        case .critical: return "CRITICAL"
        @unknown default: return "unknown"
        }
    }

    /// The hardware identifier, for example "iPhone16,1".
    static func deviceModel() -> String {
        var system = utsname()
        uname(&system)
        return Mirror(reflecting: system.machine).children.reduce("") { text, element in
            guard let value = element.value as? Int8, value != 0 else { return text }
            return text + String(UnicodeScalar(UInt8(value)))
        }
    }

    static func isDebuggerAttached() -> Bool {
        var info = kinfo_proc()
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        var size = MemoryLayout<kinfo_proc>.stride
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        return result == 0 && (info.kp_proc.p_flag & P_TRACED) != 0
    }
}

/// Adds up every chunk rendered since a narration was requested, so one line at "narration ready" shows where the
/// whole wait went. Background pre-warm and pre-render chunks are included if they overlap (they normally wait).
struct AudioTimingTotals {
    var chunks = 0
    var newGeneratorLengths = 0
    var audioSeconds = 0.0
    var wallSeconds = 0.0
    var duration = 0.0
    var f0 = 0.0
    var f0Predict = 0.0
    var decoder = 0.0
    var decoderPredict = 0.0
    var hnsfSwift = 0.0
    var generatorPrep = 0.0
    var generatorPredict = 0.0
    var modelOpen = 0.0
    var swiftOther = 0.0
    var thermalAtStart = ProcessInfo.processInfo.thermalState

    mutating func add(_ result: SynthesisResult, newGeneratorLength: Bool) {
        let t = result.timings
        chunks += 1
        if newGeneratorLength { newGeneratorLengths += 1 }
        audioSeconds += Double(result.audio.count) / Double(PipelineConstants.sampleRate)
        wallSeconds += result.wallTimeSeconds
        duration += t.durationCoreML
        f0 += t.f0ntrainCoreML
        f0Predict += t.f0Predict
        decoder += t.decoderPre
        decoderPredict += t.decoderPrePredict
        hnsfSwift += t.hnsfSwift
        generatorPrep += t.generatorPrep
        generatorPredict += t.generatorPredict
        modelOpen += t.modelOpen
        swiftOther += t.alignment + t.matrixOps + t.padding + t.trim
    }

    var summary: String {
        func f(_ x: Double) -> String { String(format: "%.1f", x) }
        let perAudio = audioSeconds > 0 ? wallSeconds / audioSeconds : 0
        let thermalNow = ProcessInfo.processInfo.thermalState
        return "\(chunks) chunk(s), \(f(audioSeconds)) s of audio in \(f(wallSeconds)) s of rendering (\(String(format: "%.2f", perAudio)) s per audio s), \(newGeneratorLengths) new generator length(s). Seconds by stage: duration \(f(duration)); f0 \(f(f0)) (of which prediction \(f(f0Predict))); decoder \(f(decoder)) (prediction \(f(decoderPredict))); harmonic source in Swift \(f(hnsfSwift)); generator input prep in Swift \(f(generatorPrep)); generator prediction \(f(generatorPredict)); model opening \(f(modelOpen)); alignment, matrix, padding and trim in Swift \(f(swiftOther)). Thermal state \(AudioTimingDiagnostics.thermalName(thermalAtStart)) at the request, \(AudioTimingDiagnostics.thermalName(thermalNow)) now."
    }
}

/// Where Core ML decided each model's operations would run (GPU, Neural Engine or CPU), read from the compiled copies
/// in the compiled-model cache. Answers "is the generator really on the GPU". Runs once per launch in the background,
/// after the first narration is ready, so it does not delay it. Turn it off with `AppConfig.logComputePlan` if it ever
/// disturbs a timing run. Uses `MLComputePlan` (iOS 17.4 and later; the app targets iOS 18).
enum ComputePlanReport {
    static var cacheDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KokoroCoreMLCompiled", isDirectory: true)
    }

    static func run() async {
        guard AppConfig.logAudioTimings, AppConfig.logComputePlan, let directory = cacheDirectory else { return }
        let started = CFAbsoluteTimeGetCurrent()
        let bundles = ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "mlmodelc" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        audioTimingLog("compute plan: reading \(bundles.count) compiled model(s) from the cache")
        for bundle in bundles {
            await report(bundle: bundle)
        }
        audioTimingLog("compute plan: finished in \(KokoroPipelineDiagnostics.seconds(since: started))")
    }

    /// The compute setting the pipeline uses for each package (see `KokoroPipeline.swift`). Duration functions of size
    /// 128 and above run on the CPU only; the plan shows them as if the GPU were allowed, to see what the GPU could take.
    private static func allowedUnits(for packageName: String) -> MLComputeUnits {
        packageName.contains("decoder_pre") ? .cpuAndNeuralEngine : .cpuAndGPU
    }

    private static func report(bundle: URL) async {
        let name = bundle.deletingPathExtension().lastPathComponent
        let units = allowedUnits(for: name)
        do {
            let base = MLModelConfiguration()
            base.computeUnits = units
            let basePlan = try await MLComputePlan.load(contentsOf: bundle, configuration: base)
            guard case let .program(baseProgram) = basePlan.modelStructure else {
                audioTimingLog("compute plan \(name): not an ML program, skipped")
                return
            }
            let functionNames = baseProgram.functions.keys.sorted()
            for functionName in functionNames {
                var plan = basePlan
                if functionNames.count > 1 {
                    let config = MLModelConfiguration()
                    config.computeUnits = units
                    config.functionName = functionName
                    plan = try await MLComputePlan.load(contentsOf: bundle, configuration: config)
                }
                guard case let .program(program) = plan.modelStructure, let function = program.functions[functionName] else { continue }
                var total = 0, gpu = 0, neuralEngine = 0, cpu = 0, notOnGPU = 0
                var cpuOperators: [String: Int] = [:]
                for operation in function.block.operations where operation.operatorName != "const" {
                    guard let usage = plan.deviceUsage(for: operation) else { continue }
                    total += 1
                    switch usage.preferred {
                    case .gpu:
                        gpu += 1
                    case .neuralEngine:
                        neuralEngine += 1
                    case .cpu:
                        cpu += 1
                        cpuOperators[operation.operatorName, default: 0] += 1
                    @unknown default:
                        break
                    }
                    let gpuCapable = usage.supported.contains { device in
                        if case .gpu = device { return true }
                        return false
                    }
                    if !gpuCapable { notOnGPU += 1 }
                }
                let topCPU = cpuOperators.sorted { $0.value > $1.value }.prefix(5).map { "\($0.key) x\($0.value)" }.joined(separator: ", ")
                audioTimingLog("compute plan \(name) [\(functionName)] with \(KokoroPipelineDiagnostics.describe(units)) allowed: \(total) operation(s); prefer GPU \(gpu), Neural Engine \(neuralEngine), CPU \(cpu); \(notOnGPU) cannot run on the GPU\(topCPU.isEmpty ? "" : "; most common CPU operations: \(topCPU)")")
            }
        } catch {
            audioTimingLog("compute plan \(name): could not be read (\(error.localizedDescription))")
        }
    }
}
