import XCTest
import CoreML
import Metal
import MetalPerformanceShaders
import MetalPerformanceShadersGraph
@testable import FamilyRoadShow

// MARK: - GPU diagnostics for the narration speed investigation (other/narration-speed-investigation-v1.md, Nov 16, 2026)
//
// A DIAGNOSTIC, not a regression test. Run it by hand on a real iPhone (the `FamilyRoadShowLocalTests` scheme, pick the
// phone as the destination, then run one test method at a time from the diamond next to it). It is skipped in the
// Simulator, whose GPU path is different. Every test prints `[FamilyRoadShow/GPUDiag]` lines to the Xcode console and also
// saves them as a text attachment on the test result (Report navigator > the test > Attachments), so the numbers can be
// copied out. The only assertions are sanity checks (something ran, times are positive): there is no iOS 26 baseline to
// compare against, so the numbers are what matter, not pass or fail.
//
// What each test answers:
//   test0_Environment            The conditions of the run (device, iOS, Debug or Release, debugger, Metal switches, thermal).
//   test1_RawMetalMatmul         Is the GPU itself healthy? Plain Metal matrix multiply, no Core ML, in GFLOPS. If this is
//                                far below what the same phone gives on other days or another iPhone gives, the GPU is
//                                throttled or its clocks are low, and Core ML is not the place to look.
//   test2_MPSGraphConvolution    Is the MPSGraph convolution path slow? A one-layer MPSGraph (convolution and transposed
//                                convolution, the operations the generator is made of) at generator-like sizes, in GFLOPS,
//                                next to the matmul figure. Core ML's GPU path runs through MPSGraph.
//   test3_GeneratorFlexibleOnGPU The real flexible generator package on the GPU at 3, 7.5, 15 and 30 seconds of output:
//                                load time, first call, steady calls, seconds per output second.
//   test4_GeneratorFixedOnGPU    The same for the fixed-length packages (3, 10, 30 s). Skipped if they were removed from the app.
//   test5_GeneratorComputeUnits  The 3 second generator (flexible and fixed) under each compute setting: GPU, all,
//                                Neural Engine, CPU only. If CPU only is not far slower than the GPU, or the Neural Engine
//                                or "all" is faster, that points straight at the cause. Can take several minutes: Core ML
//                                may spend a long time preparing the Neural Engine and CPU versions.
//
// Reading the results is in the investigation doc. The app's own figure to compare with: the generator takes about
// 0.5 s per second of output on the GPU (about 0.08 s was reported for an iPhone 15 Pro by upstream; 0.13 s for the whole
// pipeline in our own October 4 timing).
//
// If a test crashes the app (MPSGraph can abort the process), the last `[FamilyRoadShow/GPUDiag]` line in the console shows what
// was running; the attachment is only saved when a test finishes.

private enum GPUDiagnosticsError: Error {
    case message(String)
}

/// Compiled copies of the narration packages, shared by the tests in one run (compiling takes seconds each).
private enum DiagnosticsCompiledCache {
    static var urls: [String: URL] = [:]
}

final class GPUDiagnosticsTests: XCTestCase {

    private var lines: [String] = []

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    override func setUpWithError() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("The GPU diagnostics need a real iPhone: the Simulator's GPU path is different.")
        #else
        lines = []
        #endif
    }

    override func tearDownWithError() throws {
        guard !lines.isEmpty else { return }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "GPU diagnostics log"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func log(_ text: String) {
        let line = "[FamilyRoadShow/GPUDiag] \(Self.clock.string(from: Date())) \(text)"
        print(line)
        lines.append(line)
    }

    private func thermal() -> String {
        AudioTimingDiagnostics.thermalName(ProcessInfo.processInfo.thermalState)
    }

    private func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }

    private func formatted(_ value: Double, _ digits: Int = 2) -> String {
        String(format: "%.\(digits)f", value)
    }

    // MARK: - Environment

    func test0_Environment() throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        guard let device = MTLCreateSystemDefaultDevice() else {
            XCTFail("No Metal device")
            return
        }
        let workingSetGB = Double(device.recommendedMaxWorkingSetSize) / 1_073_741_824
        log("Metal device: \(device.name); unified memory: \(device.hasUnifiedMemory); recommended working set \(formatted(workingSetGB)) GB; max threads per threadgroup \(device.maxThreadsPerThreadgroup.width)")
        let families: [(String, MTLGPUFamily)] = [("apple7", .apple7), ("apple8", .apple8), ("apple9", .apple9)]
        let supported = families.filter { device.supportsFamily($0.1) }.map { $0.0 }
        log("GPU families supported: \(supported.joined(separator: ", "))")
        let directory = Bundle.main.url(forResource: "KokoroCoreML", withExtension: nil)
        log("narration model folder in the app: \(directory == nil ? "NOT FOUND" : "found")")
        if let directory {
            let names = ["kokoro_decoder_har_post_range.mlpackage", "kokoro_decoder_har_post_3s.mlpackage",
                         "kokoro_decoder_har_post_10s.mlpackage", "kokoro_decoder_har_post_30s.mlpackage"]
            for name in names {
                let exists = FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path)
                log("  \(name): \(exists ? "present" : "absent")")
            }
        }
        XCTAssertNotNil(directory)
    }

    // MARK: - Raw Metal

    private func fill(_ buffer: MTLBuffer, halfPrecision: Bool) {
        if halfPrecision {
            let count = buffer.length / 2
            let pointer = buffer.contents().bindMemory(to: UInt16.self, capacity: count)
            for index in 0..<count { pointer[index] = 0x211F } // 0.01 in half precision
        } else {
            let count = buffer.length / 4
            let pointer = buffer.contents().bindMemory(to: Float.self, capacity: count)
            for index in 0..<count { pointer[index] = 0.01 }
        }
    }

    func test1_RawMetalMatmul() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            XCTFail("No Metal device or command queue")
            return
        }
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        let sizes: [(Int, MPSDataType)] = [(1024, .float16), (2048, .float16), (1024, .float32), (2048, .float32)]
        var anyMeasured = false
        for (n, type) in sizes {
            let rowBytes = MPSMatrixDescriptor.rowBytes(forColumns: n, dataType: type)
            let descriptor = MPSMatrixDescriptor(rows: n, columns: n, rowBytes: rowBytes, dataType: type)
            guard let bufferA = device.makeBuffer(length: rowBytes * n, options: .storageModeShared),
                  let bufferB = device.makeBuffer(length: rowBytes * n, options: .storageModeShared),
                  let bufferC = device.makeBuffer(length: rowBytes * n, options: .storageModeShared) else {
                log("matmul \(n): could not allocate buffers")
                continue
            }
            fill(bufferA, halfPrecision: type == .float16)
            fill(bufferB, halfPrecision: type == .float16)
            let matrixA = MPSMatrix(buffer: bufferA, descriptor: descriptor)
            let matrixB = MPSMatrix(buffer: bufferB, descriptor: descriptor)
            let matrixC = MPSMatrix(buffer: bufferC, descriptor: descriptor)
            let multiplication = MPSMatrixMultiplication(device: device, transposeLeft: false, transposeRight: false,
                                                         resultRows: n, resultColumns: n, interiorColumns: n, alpha: 1.0, beta: 0.0)
            var times: [Double] = []
            for iteration in 0..<13 {
                guard let commandBuffer = queue.makeCommandBuffer() else { break }
                multiplication.encode(commandBuffer: commandBuffer, leftMatrix: matrixA, rightMatrix: matrixB, resultMatrix: matrixC)
                commandBuffer.commit()
                commandBuffer.waitUntilCompleted()
                if iteration >= 3 { times.append(commandBuffer.gpuEndTime - commandBuffer.gpuStartTime) }
            }
            guard !times.isEmpty else { continue }
            let flops = 2.0 * pow(Double(n), 3)
            let typical = median(times)
            let best = times.min() ?? typical
            anyMeasured = anyMeasured || typical > 0
            log("raw Metal matmul \(n)x\(n) \(type == .float16 ? "fp16" : "fp32"): median \(formatted(typical * 1000, 1)) ms = \(formatted(flops / typical / 1e9, 0)) GFLOPS (best \(formatted(flops / best / 1e9, 0)) GFLOPS); thermal \(thermal())")
        }
        XCTAssertTrue(anyMeasured)
    }

    // MARK: - MPSGraph

    private func graphConvolution(device: MPSGraphDevice, queue: MTLCommandQueue, channels: Int, length: Int, kernel: Int,
                                  transposed: Bool, dataType: MPSDataType, dilation: Int = 1) -> (median: Double, gflops: Double)? {
        let graph = MPSGraph()
        let strideX = transposed ? 2 : 1
        let kernelWidth = transposed ? 4 : kernel
        let padding = transposed ? 1 : dilation * (kernel - 1) / 2
        guard let descriptor = MPSGraphConvolution2DOpDescriptor(
            strideInX: strideX, strideInY: 1, dilationRateInX: transposed ? 1 : dilation, dilationRateInY: 1, groups: 1,
            paddingLeft: padding, paddingRight: padding, paddingTop: 0, paddingBottom: 0,
            paddingStyle: .explicit, dataLayout: .NCHW, weightsLayout: .OIHW) else {
            return nil
        }
        let inputShape: [NSNumber] = [1, NSNumber(value: channels), 1, NSNumber(value: length)]
        let weightShape: [NSNumber] = [NSNumber(value: channels), NSNumber(value: channels), 1, NSNumber(value: kernelWidth)]
        let input = graph.placeholder(shape: inputShape, dataType: dataType, name: "x")
        let weights = graph.placeholder(shape: weightShape, dataType: dataType, name: "w")
        let output: MPSGraphTensor
        if transposed {
            let outputShape: [NSNumber] = [1, NSNumber(value: channels), 1, NSNumber(value: length * 2)]
            output = graph.convolutionTranspose2D(input, weights: weights, outputShape: outputShape, descriptor: descriptor, name: "y")
        } else {
            output = graph.convolution2D(input, weights: weights, descriptor: descriptor, name: "y")
        }

        func tensorData(elements: Int, shape: [NSNumber]) -> MPSGraphTensorData {
            let data: Data
            if dataType == .float16 {
                data = [UInt16](repeating: 0x211F, count: elements).withUnsafeBytes { Data($0) }
            } else {
                data = [Float](repeating: 0.01, count: elements).withUnsafeBytes { Data($0) }
            }
            return MPSGraphTensorData(device: device, data: data, shape: shape, dataType: dataType)
        }
        let feeds: [MPSGraphTensor: MPSGraphTensorData] = [
            input: tensorData(elements: channels * length, shape: inputShape),
            weights: tensorData(elements: channels * channels * kernelWidth, shape: weightShape),
        ]
        var times: [Double] = []
        for iteration in 0..<10 {
            let start = CFAbsoluteTimeGetCurrent()
            let results = graph.run(with: queue, feeds: feeds, targetTensors: [output], targetOperations: nil)
            let elapsed = CFAbsoluteTimeGetCurrent() - start
            guard results[output] != nil else { return nil }
            if iteration >= 2 { times.append(elapsed) } // the first runs include MPSGraph's own compile
        }
        let typical = median(times)
        guard typical > 0 else { return nil }
        let flops = 2.0 * Double(channels) * Double(channels) * Double(kernelWidth) * Double(length)
        return (typical, flops / typical / 1e9)
    }

    func test2_MPSGraphConvolution() throws {
        guard let metal = MTLCreateSystemDefaultDevice(), let queue = metal.makeCommandQueue() else {
            XCTFail("No Metal device or command queue")
            return
        }
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        let device = MPSGraphDevice(mtlDevice: metal)
        // (channels, length in samples at that layer, kernel width): generator-like layers, from the wide, short
        // start of the network to the narrow, long end. Sizes are generic, not read from the model.
        let cases: [(channels: Int, length: Int, kernel: Int)] = [(512, 600, 3), (256, 2400, 7), (128, 9600, 11), (64, 19200, 11)]
        var anyMeasured = false
        for dataType in [MPSDataType.float16, .float32] {
            for transposed in [false, true] {
                for item in cases {
                    let name = "\(transposed ? "transposed convolution (stride 2, kernel 4)" : "convolution (kernel \(item.kernel))") \(item.channels) channels x \(item.length) samples, \(dataType == .float16 ? "fp16" : "fp32")"
                    if let result = graphConvolution(device: device, queue: queue, channels: item.channels, length: item.length,
                                                     kernel: item.kernel, transposed: transposed, dataType: dataType) {
                        anyMeasured = true
                        log("MPSGraph \(name): median \(formatted(result.median * 1000, 1)) ms = \(formatted(result.gflops, 0)) GFLOPS; thermal \(thermal())")
                    } else {
                        log("MPSGraph \(name): FAILED to build or run")
                    }
                }
            }
        }
        XCTAssertTrue(anyMeasured)
    }

    // MARK: - Core ML generator

    private func compiledURL(package name: String) async throws -> URL {
        if let cached = DiagnosticsCompiledCache.urls[name] { return cached }
        guard let directory = Bundle.main.url(forResource: "KokoroCoreML", withExtension: nil) else {
            throw XCTSkip("The KokoroCoreML folder is not in the app bundle.")
        }
        let source = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw XCTSkip("\(name) is not in the app bundle.")
        }
        let start = CFAbsoluteTimeGetCurrent()
        let compiled = try await MLModel.compileModel(at: source)
        log("compiled \(name) in \(formatted(CFAbsoluteTimeGetCurrent() - start)) s")
        DiagnosticsCompiledCache.urls[name] = compiled
        return compiled
    }

    private func fill(_ array: MLMultiArray, ones: Bool, random: Bool = false) throws {
        switch array.dataType {
        case .float32:
            let pointer = array.dataPointer.bindMemory(to: Float.self, capacity: array.count)
            if random && !ones {
                // Fixed-seed pseudo-random values in -0.5...0.5, so two runs and two compute settings see the same input.
                var state: UInt64 = 0x9E37_79B9_7F4A_7C15
                for index in 0..<array.count {
                    state ^= state << 13
                    state ^= state >> 7
                    state ^= state << 17
                    pointer[index] = (Float(state % 2001) / 1000 - 1) * 0.5
                }
                return
            }
            let value: Float = ones ? 1.0 : 0.01
            for index in 0..<array.count { pointer[index] = value }
        case .float16:
            let pointer = array.dataPointer.bindMemory(to: UInt16.self, capacity: array.count)
            let value: UInt16 = ones ? 0x3C00 : 0x211F
            for index in 0..<array.count { pointer[index] = value }
        default:
            throw GPUDiagnosticsError.message("unexpected input data type \(array.dataType.rawValue)")
        }
    }

    /// Builds every input of a generator package: x_pre, har and ref_s with small constant values, masks of ones, the
    /// time axes sized as the app does (flexible: `factor * frames + extra` from each input's range; fixed: as declared).
    private func makeInputs(for model: MLModel, frames requested: Int?, random: Bool = false) throws -> (provider: MLDictionaryFeatureProvider, frames: Int) {
        let descriptions = model.modelDescription.inputDescriptionsByName
        guard let xPreConstraint = descriptions["x_pre"]?.multiArrayConstraint else {
            throw GPUDiagnosticsError.message("the model has no x_pre input")
        }
        let xPreRange = flexibleTimeRange(of: model, input: "x_pre")
        let frames: Int
        if let xPreRange {
            frames = min(max(requested ?? xPreRange.lowerBound, xPreRange.lowerBound), xPreRange.upperBound)
        } else {
            frames = xPreConstraint.shape.last?.intValue ?? 0
        }
        var features: [String: MLFeatureValue] = [:]
        for (name, inputDescription) in descriptions {
            guard let constraint = inputDescription.multiArrayConstraint else { continue }
            var shape = constraint.shape.map { $0.intValue }
            if let range = flexibleTimeRange(of: model, input: name), let xPreRange, !shape.isEmpty {
                let factor = range.upperBound / xPreRange.upperBound
                let extra = range.upperBound - factor * xPreRange.upperBound
                shape[shape.count - 1] = factor * frames + extra
            }
            let array = try MLMultiArray(shape: shape.map { NSNumber(value: $0) }, dataType: constraint.dataType)
            try fill(array, ones: name.hasPrefix("mask"), random: random)
            features[name] = MLFeatureValue(multiArray: array)
        }
        return (try MLDictionaryFeatureProvider(dictionary: features), frames)
    }

    /// The synchronous `prediction(from:)`, the one the app calls. Inside an `async` test the plain call would pick
    /// Core ML's async version (a different path), so the call sits in a synchronous function.
    private func predictOnce(_ model: MLModel, _ provider: MLFeatureProvider) throws {
        _ = try model.prediction(from: provider)
    }

    private func predictOutput(_ model: MLModel, _ provider: MLFeatureProvider) throws -> MLFeatureProvider {
        try model.prediction(from: provider)
    }

    private func halfToFloat(_ bits: UInt16) -> Float {
        let sign: Float = (bits & 0x8000) != 0 ? -1 : 1
        let exponent = Int((bits >> 10) & 0x1F)
        let mantissa = Float(bits & 0x3FF)
        if exponent == 0 { return sign * mantissa * Float(sign: .plus, exponent: -24, significand: 1) }
        if exponent == 31 { return mantissa == 0 ? sign * Float.infinity : Float.nan }
        return sign * (1 + mantissa / 1024) * Float(sign: .plus, exponent: exponent - 15, significand: 1)
    }

    private func floatValues(of array: MLMultiArray) -> [Float] {
        switch array.dataType {
        case .float32:
            let pointer = array.dataPointer.bindMemory(to: Float.self, capacity: array.count)
            return Array(UnsafeBufferPointer(start: pointer, count: array.count))
        case .float16:
            let pointer = array.dataPointer.bindMemory(to: UInt16.self, capacity: array.count)
            return (0..<array.count).map { halfToFloat(pointer[$0]) }
        default:
            return []
        }
    }

    /// Loads one generator package with one compute setting, runs it once cold and then `runs` times, and logs the lot.
    /// Returns the median seconds per second of output, or nil when it could not load or run.
    @discardableResult
    private func measureGenerator(package: String, label: String, units: MLComputeUnits, frames requested: Int?, runs: Int = 5) async throws -> Double? {
        let compiled = try await compiledURL(package: package)
        let unitsName = KokoroPipelineDiagnostics.describe(units)
        do {
            let configuration = MLModelConfiguration()
            configuration.computeUnits = units
            let loadStart = CFAbsoluteTimeGetCurrent()
            let model = try MLModel(contentsOf: compiled, configuration: configuration)
            let loadSeconds = CFAbsoluteTimeGetCurrent() - loadStart
            let (provider, frames) = try makeInputs(for: model, frames: requested)
            let outputSeconds = Double(frames) / PipelineConstants.f0FrameRate
            let firstStart = CFAbsoluteTimeGetCurrent()
            try predictOnce(model, provider)
            let firstCall = CFAbsoluteTimeGetCurrent() - firstStart
            var times: [Double] = []
            for _ in 0..<runs {
                let start = CFAbsoluteTimeGetCurrent()
                try predictOnce(model, provider)
                times.append(CFAbsoluteTimeGetCurrent() - start)
            }
            let typical = median(times)
            let perSecond = typical / outputSeconds
            let runsText = times.map { formatted($0) }.joined(separator: ", ")
            log("GENERATOR \(label) [\(unitsName)] \(frames) frames = \(formatted(outputSeconds, 1)) s of audio: load \(formatted(loadSeconds)) s; first call \(formatted(firstCall)) s; next \(runs): \(runsText) s; median \(formatted(typical)) s = \(formatted(perSecond)) s per audio s; thermal \(thermal())")
            return perSecond
        } catch {
            log("GENERATOR \(label) [\(unitsName)] \(requested.map { "\($0) frames" } ?? "fixed length"): FAILED: \(error.localizedDescription)")
            return nil
        }
    }

    func test3_GeneratorFlexibleOnGPU() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        var results: [Double] = []
        for frames in [240, 600, 1200, 2400] {
            if let perSecond = try await measureGenerator(package: "kokoro_decoder_har_post_range.mlpackage", label: "flexible", units: .cpuAndGPU, frames: frames) {
                results.append(perSecond)
            }
        }
        log("flexible generator on the GPU, seconds per audio second at 3, 7.5, 15 and 30 s: \(results.map { formatted($0) }.joined(separator: ", "))")
        XCTAssertFalse(results.isEmpty)
    }

    func test4_GeneratorFixedOnGPU() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        var results: [Double] = []
        for bucket in [3, 10, 30] {
            if let perSecond = try await measureGenerator(package: "kokoro_decoder_har_post_\(bucket)s.mlpackage", label: "fixed \(bucket) s", units: .cpuAndGPU, frames: nil) {
                results.append(perSecond)
            }
        }
        log("fixed generators on the GPU, seconds per audio second at 3, 10 and 30 s: \(results.map { formatted($0) }.joined(separator: ", "))")
        XCTAssertFalse(results.isEmpty)
    }

    func test5_GeneratorComputeUnits() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        let settings: [MLComputeUnits] = [.cpuAndGPU, .all, .cpuAndNeuralEngine, .cpuOnly]
        var table: [String] = []
        for units in settings {
            if let perSecond = try await measureGenerator(package: "kokoro_decoder_har_post_range.mlpackage", label: "flexible", units: units, frames: 240, runs: 3) {
                table.append("flexible 3 s, \(KokoroPipelineDiagnostics.describe(units)): \(formatted(perSecond)) s per audio s")
            } else {
                table.append("flexible 3 s, \(KokoroPipelineDiagnostics.describe(units)): did not run")
            }
        }
        for units in settings {
            if let perSecond = try await measureGenerator(package: "kokoro_decoder_har_post_3s.mlpackage", label: "fixed 3 s", units: units, frames: nil, runs: 3) {
                table.append("fixed 3 s, \(KokoroPipelineDiagnostics.describe(units)): \(formatted(perSecond)) s per audio s")
            } else {
                table.append("fixed 3 s, \(KokoroPipelineDiagnostics.describe(units)): did not run")
            }
        }
        log("compute setting summary:")
        for row in table { log("  \(row)") }
        XCTAssertFalse(table.isEmpty)
    }

    // MARK: - The other operations of the generator

    /// Median wall time of one `graph.run` (after warm-up runs, which include MPSGraph's own compile).
    private func timeGraph(_ graph: MPSGraph, queue: MTLCommandQueue, feeds: [MPSGraphTensor: MPSGraphTensorData], target: MPSGraphTensor) -> Double? {
        var times: [Double] = []
        for iteration in 0..<12 {
            let start = CFAbsoluteTimeGetCurrent()
            let results = graph.run(with: queue, feeds: feeds, targetTensors: [target], targetOperations: nil)
            let elapsed = CFAbsoluteTimeGetCurrent() - start
            guard results[target] != nil else { return nil }
            if iteration >= 2 { times.append(elapsed) }
        }
        let typical = median(times)
        return typical > 0 ? typical : nil
    }

    /// The generator's resblocks use dilated convolutions (dilation 1, 3 and 5), a sine activation and instance
    /// normalization between them, none of which `test2` covers. This times each at the generator's high-rate stage
    /// (128 channels, 4800 samples per second of audio; 9600 samples = 2 s of audio).
    func test6_MPSGraphGeneratorOperations() throws {
        guard let metal = MTLCreateSystemDefaultDevice(), let queue = metal.makeCommandQueue() else {
            XCTFail("No Metal device or command queue")
            return
        }
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        let device = MPSGraphDevice(mtlDevice: metal)
        var anyMeasured = false

        // Dilated convolutions: (kernel, dilation) pairs the generator uses.
        for dataType in [MPSDataType.float16, .float32] {
            for (kernel, dilation) in [(3, 1), (3, 5), (7, 1), (7, 3), (11, 1), (11, 5)] {
                let name = "convolution kernel \(kernel) dilation \(dilation) 128 channels x 9600 samples, \(dataType == .float16 ? "fp16" : "fp32")"
                if let result = graphConvolution(device: device, queue: queue, channels: 128, length: 9600, kernel: kernel,
                                                 transposed: false, dataType: dataType, dilation: dilation) {
                    anyMeasured = true
                    log("MPSGraph \(name): median \(formatted(result.median * 1000, 1)) ms = \(formatted(result.gflops, 0)) GFLOPS (per second of audio: \(formatted(result.median * 500, 1)) ms)")
                } else {
                    log("MPSGraph \(name): FAILED to build or run")
                }
            }
        }

        // Sine activation and instance normalization on a [1, 128, 1, 9600] tensor.
        for dataType in [MPSDataType.float16, .float32] {
            let label = dataType == .float16 ? "fp16" : "fp32"
            let elements = 128 * 9600
            let shape: [NSNumber] = [1, 128, 1, 9600]
            let data: Data
            if dataType == .float16 {
                data = [UInt16](repeating: 0x211F, count: elements).withUnsafeBytes { Data($0) }
            } else {
                data = [Float](repeating: 0.01, count: elements).withUnsafeBytes { Data($0) }
            }

            let snakeGraph = MPSGraph()
            let snakeInput = snakeGraph.placeholder(shape: shape, dataType: dataType, name: "x")
            let sine = snakeGraph.sin(with: snakeInput, name: "sin")
            let squared = snakeGraph.multiplication(sine, sine, name: "sin2")
            let snakeOutput = snakeGraph.addition(snakeInput, squared, name: "snake")
            let snakeData = MPSGraphTensorData(device: device, data: data, shape: shape, dataType: dataType)
            if let typical = timeGraph(snakeGraph, queue: queue, feeds: [snakeInput: snakeData], target: snakeOutput) {
                anyMeasured = true
                log("MPSGraph snake activation (sin, multiply, add) 128 x 9600, \(label): median \(formatted(typical * 1000, 2)) ms (per second of audio: \(formatted(typical * 500, 2)) ms; about 18 of these per stage in the generator)")
            } else {
                log("MPSGraph snake activation \(label): FAILED")
            }

            let normGraph = MPSGraph()
            let normInput = normGraph.placeholder(shape: shape, dataType: dataType, name: "x")
            let mean = normGraph.mean(of: normInput, axes: [3], name: "mean")
            let centered = normGraph.subtraction(normInput, mean, name: "centered")
            let squares = normGraph.multiplication(centered, centered, name: "squares")
            let variance = normGraph.mean(of: squares, axes: [3], name: "variance")
            let epsilon = normGraph.constant(1e-5, dataType: dataType)
            let deviation = normGraph.squareRoot(with: normGraph.addition(variance, epsilon, name: "variance_eps"), name: "deviation")
            let normOutput = normGraph.division(centered, deviation, name: "normalized")
            let normData = MPSGraphTensorData(device: device, data: data, shape: shape, dataType: dataType)
            if let typical = timeGraph(normGraph, queue: queue, feeds: [normInput: normData], target: normOutput) {
                anyMeasured = true
                log("MPSGraph instance normalization (mean, subtract, square, mean, sqrt, divide) 128 x 9600, \(label): median \(formatted(typical * 1000, 2)) ms (per second of audio: \(formatted(typical * 500, 2)) ms; about 18 of these per stage in the generator)")
            } else {
                log("MPSGraph instance normalization \(label): FAILED")
            }
        }
        XCTAssertTrue(anyMeasured)
    }

    // MARK: - Where Core ML puts the generator's operations, and what it thinks they cost

    private func deviceName(_ device: MLComputeDevice) -> String {
        switch device {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .neuralEngine: return "Neural Engine"
        @unknown default: return "other"
        }
    }

    /// Core ML's own estimate of each operation's relative cost (`MLComputePlan.estimatedCost`, weights that add up to
    /// about 1), by device and by operator, for the flexible and the 3 s fixed generator. If operations placed on the CPU
    /// carry a large share of the cost, they are the slow part; if the cost is spread over many cheap operations, the
    /// per-operation overhead is.
    func test7_GeneratorComputePlanCosts() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        var anyPlan = false
        for package in ["kokoro_decoder_har_post_range.mlpackage", "kokoro_decoder_har_post_3s.mlpackage"] {
            let compiled = try await compiledURL(package: package)
            do {
                let configuration = MLModelConfiguration()
                configuration.computeUnits = .cpuAndGPU
                let plan = try await MLComputePlan.load(contentsOf: compiled, configuration: configuration)
                guard case let .program(program) = plan.modelStructure, let function = program.functions["main"] else {
                    log("compute plan costs \(package): no main function found")
                    continue
                }
                var totalWeight = 0.0
                var weightByDevice: [String: Double] = [:]
                var countByDevice: [String: Int] = [:]
                var weightByOperator: [String: Double] = [:]
                var cpuRows: [(String, Double, String)] = []
                for operation in function.block.operations where operation.operatorName != "const" {
                    let weight = plan.estimatedCost(of: operation)?.weight ?? 0
                    let device = plan.deviceUsage(for: operation).map { deviceName($0.preferred) } ?? "unknown"
                    totalWeight += weight
                    weightByDevice[device, default: 0] += weight
                    countByDevice[device, default: 0] += 1
                    weightByOperator["\(operation.operatorName) on \(device)", default: 0] += weight
                    if device == "CPU" {
                        cpuRows.append((operation.operatorName, weight, operation.outputs.map { $0.name }.joined(separator: ",")))
                    }
                }
                anyPlan = true
                log("compute plan costs \(package): \(countByDevice.values.reduce(0, +)) operations, total weight \(formatted(totalWeight, 3))")
                for (device, weight) in weightByDevice.sorted(by: { $0.value > $1.value }) {
                    log("  \(device): \(countByDevice[device] ?? 0) operations, \(formatted(totalWeight > 0 ? weight / totalWeight * 100 : 0, 1))% of the estimated cost")
                }
                log("  the 12 costliest operator and device pairs:")
                for (name, weight) in weightByOperator.sorted(by: { $0.value > $1.value }).prefix(12) {
                    log("    \(name): \(formatted(totalWeight > 0 ? weight / totalWeight * 100 : 0, 1))%")
                }
                log("  operations placed on the CPU (\(cpuRows.count)):")
                for row in cpuRows.sorted(by: { $0.1 > $1.1 }).prefix(15) {
                    log("    \(row.0) -> \(row.2): \(formatted(totalWeight > 0 ? row.1 / totalWeight * 100 : 0, 2))%")
                }
            } catch {
                log("compute plan costs \(package): FAILED: \(error.localizedDescription)")
            }
        }
        XCTAssertTrue(anyPlan)
    }

    // MARK: - The generator on the CPU only: speed at every size, and whether the audio matches the GPU's

    /// `test5` found the 3 s fixed generator 17 times faster on the CPU than on the GPU. This runs every fixed size on
    /// the CPU only, to see whether that holds for longer audio.
    func test8_GeneratorFixedOnCPU() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        var results: [String] = []
        for bucket in [3, 7, 10, 15, 30] {
            if let perSecond = try await measureGenerator(package: "kokoro_decoder_har_post_\(bucket)s.mlpackage", label: "fixed \(bucket) s", units: .cpuOnly, frames: nil) {
                results.append("\(bucket) s: \(formatted(perSecond)) s per audio s")
            } else {
                results.append("\(bucket) s: did not run")
            }
        }
        log("fixed generators on the CPU only: \(results.joined(separator: "; "))")
        XCTAssertFalse(results.isEmpty)
    }

    /// Runs the same pseudo-random input through the generator on the GPU and on the CPU only and compares the audio:
    /// NaN or infinite values, the size of the difference against the size of the signal. Small differences are expected
    /// (the two compute different rounding); a large one, or NaN on one side, would mean the CPU result cannot be used.
    func test9_GeneratorCPUMatchesGPU() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        var compared = false
        for bucket in [3, 10] {
            let package = "kokoro_decoder_har_post_\(bucket)s.mlpackage"
            let compiled = try await compiledURL(package: package)
            do {
                let gpuConfiguration = MLModelConfiguration()
                gpuConfiguration.computeUnits = .cpuAndGPU
                let cpuConfiguration = MLModelConfiguration()
                cpuConfiguration.computeUnits = .cpuOnly
                let gpuModel = try MLModel(contentsOf: compiled, configuration: gpuConfiguration)
                let cpuModel = try MLModel(contentsOf: compiled, configuration: cpuConfiguration)
                let (provider, frames) = try makeInputs(for: gpuModel, frames: nil, random: true)
                let gpuOutput = try predictOutput(gpuModel, provider)
                let cpuOutput = try predictOutput(cpuModel, provider)
                guard let key = gpuOutput.featureNames.contains("waveform") ? "waveform" : gpuOutput.featureNames.first,
                      let gpuArray = gpuOutput.featureValue(for: key)?.multiArrayValue,
                      let cpuArray = cpuOutput.featureValue(for: key)?.multiArrayValue else {
                    log("COMPARE \(bucket) s: no waveform output")
                    continue
                }
                let gpu = floatValues(of: gpuArray)
                let cpu = floatValues(of: cpuArray)
                guard !gpu.isEmpty, gpu.count == cpu.count else {
                    log("COMPARE \(bucket) s: output sizes differ or are empty (GPU \(gpu.count), CPU \(cpu.count))")
                    continue
                }
                var gpuBad = 0, cpuBad = 0
                var gpuSquares = 0.0, diffSquares = 0.0, maxDiff = 0.0, maxGPU = 0.0
                for index in 0..<gpu.count {
                    let g = gpu[index], c = cpu[index]
                    if !g.isFinite { gpuBad += 1 }
                    if !c.isFinite { cpuBad += 1 }
                    guard g.isFinite, c.isFinite else { continue }
                    let diff = Double(abs(g - c))
                    gpuSquares += Double(g) * Double(g)
                    diffSquares += diff * diff
                    maxDiff = max(maxDiff, diff)
                    maxGPU = max(maxGPU, Double(abs(g)))
                }
                let count = Double(gpu.count)
                let gpuRMS = (gpuSquares / count).squareRoot()
                let diffRMS = (diffSquares / count).squareRoot()
                compared = true
                log("COMPARE \(bucket) s (\(frames) frames, \(gpu.count) samples): non-finite values GPU \(gpuBad), CPU \(cpuBad); GPU signal RMS \(formatted(gpuRMS, 5)), peak \(formatted(maxGPU, 4)); CPU minus GPU: RMS \(formatted(diffRMS, 6)), largest \(formatted(maxDiff, 5)); difference is \(formatted(gpuRMS > 0 ? diffRMS / gpuRMS * 100 : 0, 2))% of the signal's RMS")
            } catch {
                log("COMPARE \(bucket) s: FAILED: \(error.localizedDescription)")
            }
        }
        XCTAssertTrue(compared)
    }
}
