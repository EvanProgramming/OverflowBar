cask "overflowbar" do
  version "1.6.0"
  sha256 "9c0a343aa3f62936e664d1c60be89dba692d4b10e2eaf14597f48eaaa4e10af5"

  url "https://github.com/EvanProgramming/OverflowBar/releases/download/v#{version}/OverflowBar-#{version}.dmg"
  name "OverflowBar"
  desc "Menu bar utility with native icon management and a second row"
  homepage "https://github.com/EvanProgramming/OverflowBar"

  depends_on macos: :sequoia

  app "OverflowBar.app"

  caveats do
    <<~EOS
      OverflowBar is currently distributed as an ad-hoc signed community build.
      If macOS blocks the first launch, Control-click OverflowBar in Applications
      and choose Open.

      Accessibility is required for automatic icon arrangement and native clicks.
      Screen Recording enables genuine icon previews.
    EOS
  end
end
