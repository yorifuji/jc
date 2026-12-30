import Foundation
import JunctionCore
import Testing

struct ConfigurationDecodingTests {
  @Test(arguments: [
    #"{"defaultProfile":"../Default","rules":[]}"#,
    #"{"defaultProfile":"Default","rules":[{"pattern":"bad path","profile":"Work"}]}"#,
    #"{"defaultProfile":"Default","rules":[{"pattern":"example.com","profile":".."}]}"#,
  ])
  func rejectsInvalidValuesWhenDecoding(_ json: String) {
    #expect(throws: (any Error).self) {
      try JSONDecoder().decode(Configuration.self, from: Data(json.utf8))
    }
  }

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
  func reportsLocationAndKey(_ json: String, _ location: String, _ key: String) {
    do {
      _ = try JSONDecoder().decode(Configuration.self, from: Data(json.utf8))
      Issue.record("An unknown key was accepted.")
    } catch {
      #expect(error.localizedDescription.contains("\(location) contains the unknown key “\(key)”"))
      #expect(error.localizedDescription.contains("enabled") == (location == "Rule 2"))
    }
  }
}
