import Foundation
import Metal
import Testing

// GitHub's macOS runners use a paravirtual GPU that lacks visible function tables, so evaluating a stitched graph
// crashes the test process.
let canEvaluateOnGPU: Bool = {
    if ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] != nil {
        return false
    }
    guard let device = MTLCreateSystemDefaultDevice() else {
        return false
    }
    return !device.name.localizedCaseInsensitiveContains("paravirtual")
}()

extension Trait where Self == ConditionTrait {
    static var requiresGPU: Self {
        .enabled(if: canEvaluateOnGPU, "GPU evaluation is unavailable on paravirtual GPUs (GitHub Actions)")
    }
}
