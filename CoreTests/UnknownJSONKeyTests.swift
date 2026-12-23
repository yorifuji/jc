import Foundation
import JunctionCore
import Testing

struct UnknownJSONKeyTests {
  @Test(arguments: [
    (#"{"defualtProfile":"Work","rules":[]}"#, "The configuration", "defualtProfile"),
    (#"{"defaultProfile":"Work","rules":[],"enable":false}"#, "The configuration", "enable"),
    (
      """
      {"defaultProfile":"Default","rules":[
        {"pattern":"a.test","profile":"Work"},
        {"pattern":"b.test","profile":"Work","enable":false}
      ]}
      """, "Rule 2", "enable"
    ),
  ])
  func reportsLocationAndKey(_ json: String, _ location: String, _ key: String) throws {
    let file = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try Data(json.utf8).write(to: file)
    do {
      _ = try ConfigurationLoader(fileURL: file).load()
      Issue.record("An unknown key was accepted.")
    } catch {
      #expect(error.localizedDescription.contains("\(location) contains the unknown key “\(key)”"))
      #expect(error.localizedDescription.contains("enabled") == (location == "Rule 2"))
    }
  }
}
