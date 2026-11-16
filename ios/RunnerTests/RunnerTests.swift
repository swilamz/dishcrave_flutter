import Flutter
import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {

  func testMenuRecognitionReadsSelectedImage() throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 300)).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 1200, height: 300))
      let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 72), .foregroundColor: UIColor.black]
      ("Coffee 65 EGP" as NSString).draw(at: CGPoint(x: 50, y: 50), withAttributes: attributes)
      ("Tea 40 EGP" as NSString).draw(at: CGPoint(x: 50, y: 160), withAttributes: attributes)
    }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("menu-\(UUID().uuidString).png")
    try XCTUnwrap(image.pngData()).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let completed = expectation(description: "Recognized menu text")
    AppDelegate.recognizeMenu(path: file.path) { response in
      guard let rows = response as? [[String: Any]] else {
        XCTFail("Native text recognition did not return observations: \(String(describing: response))")
        completed.fulfill(); return
      }
      let text = rows.compactMap { $0["text"] as? String }.joined(separator: " ").lowercased()
      XCTAssertTrue(text.contains("coffee"))
      XCTAssertTrue(text.contains("65"))
      XCTAssertTrue(text.contains("tea"))
      XCTAssertTrue(text.contains("40"))
      XCTAssertTrue(rows.allSatisfy { $0["x"] != nil && $0["y"] != nil })
      completed.fulfill()
    }
    waitForExpectations(timeout: 30)
  }
}
