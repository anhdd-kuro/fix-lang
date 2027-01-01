import Foundation
import FoundationModels

@objc(FLAppleCompletion)
@MainActor
final class FLAppleCompletion: NSObject {
    private static var pending: Task<Void, Never>?
    // The standalone Command Line Tools SDK can lack the @Generable macro plugin.
    private static let schema = try? GenerationSchema(
        root: DynamicGenerationSchema(name: "Completion", properties: [
            .init(name: "suggestion", schema: .init(type: String.self))
        ]), dependencies: []
    )

    @objc static func available() -> Bool {
        schema != nil && SystemLanguageModel.default.isAvailable
    }

    @objc static func cancel() {
        pending?.cancel()
        pending = nil
    }

    @objc(complete:input:reply:)
    static func complete(_ instructions: String, input: String, reply: @escaping (String) -> Void) {
        cancel()
        guard let schema, available() else {
            reply("")
            return
        }
        pending = Task {
            guard !Task.isCancelled else { return }
            // Keep each draft independent, even across fields in the same app.
            let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: instructions)
            let result: String
            do {
                let response = try await session.respond(
                    to: input, schema: schema,
                    options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 64)
                )
                result = response.content.isComplete ? response.content.jsonString : ""
            } catch {
                result = ""
            }
            guard !Task.isCancelled else { return }
            pending = nil
            reply(result)
        }
    }
}
