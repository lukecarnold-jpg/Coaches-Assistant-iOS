import Testing
import Foundation
@testable import Coaches_Assistant

/// Parses recorded Responses API bodies. The raw REST response has no top-level
/// `output_text` field, so the text must come from the `output` items.
@MainActor
struct OpenAIDrillResponseTests {
    @Test func readsOutputTextFromMessageItems() throws {
        let body = """
        {
          "output": [
            { "type": "reasoning", "id": "rs_1", "summary": [] },
            {
              "type": "message",
              "role": "assistant",
              "content": [
                { "type": "output_text", "text": "Dribble weave\\nShooting ladder", "annotations": [] }
              ]
            }
          ]
        }
        """
        let text = try OpenAIDrillService.outputText(from: Data(body.utf8))
        #expect(text == "Dribble weave\nShooting ladder")
    }

    @Test func ignoresNonTextContent() throws {
        let body = """
        { "output": [ { "type": "message", "content": [ { "type": "refusal", "refusal": "no" } ] } ] }
        """
        #expect(throws: DrillGenerationError.self) {
            try OpenAIDrillService.outputText(from: Data(body.utf8))
        }
    }

    @Test func missingOutputThrows() {
        #expect(throws: DrillGenerationError.self) {
            try OpenAIDrillService.outputText(from: Data("{}".utf8))
        }
    }
}
