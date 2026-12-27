cask "kirp" do
  version "VERSION"
  sha256 "SHA256"

  url "https://github.com/enercif/kirp/releases/download/v#{version}/kirp-#{version}.dmg"
  name "kirp"
  desc "Share just a region of the screen in any call"
  homepage "https://github.com/enercif/kirp"

  depends_on macos: :golden_gate

  app "kirp.app"

  # Not notarized yet, so macOS would block the first launch.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/kirp.app"], must_succeed: false
  end

  uninstall quit: "enercif.kirp"

  zap trash: [
    "~/Library/Application Scripts/enercif.kirp",
    "~/Library/Containers/enercif.kirp",
  ]
end
