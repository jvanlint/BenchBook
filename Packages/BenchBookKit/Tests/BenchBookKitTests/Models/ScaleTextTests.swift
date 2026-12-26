import BenchBookModel
import Testing

/// Typing 72 for a scale of 1:72 (#117).
@Suite(.issue(117))
struct ScaleTextTests {
    @Test(arguments: [
        ("72", "1:72"), (" 48 ", "1:48"), ("350", "1:350"), ("1", "1:1"),
        ("1/72", "1:72"), ("1 : 72", "1:72"), ("1 / 35", "1:35"), ("1:72", "1:72"),
    ])
    func aScaleBecomesOneToN(typed: String, stored: String) {
        #expect(ScaleText.normalized(typed) == stored)
    }

    @Test(arguments: [
        ("", ""), ("HO", "HO"), (" 1:72 & 1:48 ", "1:72 & 1:48"), ("0", "0"), ("072", "072"),
        ("2:72", "2:72"), ("1:72:1", "1:72:1"), ("72mm", "72mm"), ("1/", "1/"), ("12345", "12345"),
    ])
    func anythingElseIsKeptAsTyped(typed: String, stored: String) {
        #expect(ScaleText.normalized(typed) == stored)
    }

    @Test(arguments: [
        ("48, Tamiya F-16C", "1:48, Tamiya F-16C"), ("1/48, Tamiya F-16C", "1:48, Tamiya F-16C"),
        ("48", "1:48"), ("Tamiya F-16C", "Tamiya F-16C"), ("2 sets, spare", "2 sets, spare"),
        ("Hasegawa, 48", "Hasegawa, 48"),
    ])
    func aScaleAtTheStartOfLongerTextIsTidied(typed: String, stored: String) {
        #expect(ScaleText.normalizedLeading(typed) == stored)
    }

    @Test func kitsMatchWhicheverWayTheScaleWasTyped() {
        #expect(KitIdentity.isSameKit(brand: "Italeri", number: "1234", scale: "72", link: nil,
                                      as: ("Italeri", "1234", "1/72", nil)))
        #expect(!KitIdentity.isSameKit(brand: "Italeri", number: "1234", scale: "48", link: nil,
                                       as: ("Italeri", "1234", "1:72", nil)))
    }
}
