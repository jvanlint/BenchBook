import Testing
@testable import BenchBook

/// The text shown in the sidebar in place of a project's photo.
struct ProjectMonogramTests {
    @Test(arguments: [
        ("AH-64E", "AH"),
        ("F-18E Super Hornet", "F18"),
        ("F-35B", "F35"),
        ("P-51D Mustang", "P51"),
        ("Spitfire Mk IX", "SM"),
        ("Bismarck", "BI"),
        ("  tiger  ", "TI"),
        ("1:35 Tiger", "13"),
        ("", ""),
    ])
    func monogram(name: String, expected: String) {
        #expect(ProjectMonogram.text(for: name) == expected)
    }
}
