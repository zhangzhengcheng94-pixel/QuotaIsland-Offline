import Foundation

@main struct VerifyLocal {
  static func main() {
    guard offlineGate() == 1 else {
      print("offline gate refused")
      exit(73)
    }
    print("Sandbox denies network access.")
    for s in Source.allCases {
      let r = Readers.read(s)
      print(s.rawValue, "local source:", r != nil, "has limits:", r?.hasLimits ?? false)
    }
    print("profile check available:", GeminiBinding.active)
  }
}
