"""Stage the production launcher-menu code and tests for Swift on Linux.

The full iOS app still needs Xcode. This package checks the Foundation-only
menu transaction, using the actual protobuf types/parser from the app source.
"""
from pathlib import Path
import shutil
import sys

repo = Path(__file__).resolve().parents[1]
output = Path(sys.argv[1]).resolve()
if output == repo or repo in output.parents:
    raise SystemExit("Choose a scratch directory outside the checkout")

protobuf = (repo / "ios-app/BandNotes/Services/MiWearProtobuf.swift").read_text(encoding="utf-8")
models = protobuf.split("public enum MiWearAuthVariant", 1)[0]
def method(name):
    start = protobuf.index("    public static func " + name + "(")
    opening = protobuf.index("{", start)
    depth = 1
    position = opening + 1
    while depth:
        if protobuf[position] == "{":
            depth += 1
        elif protobuf[position] == "}":
            depth -= 1
        position += 1
    return protobuf[start:position]

parser = method("parsePacket") + "\n" + method("buildAuthDeviceInfo")
if "MiWearCrypto" in models + parser:
    raise SystemExit("The menu-only package unexpectedly depends on the crypto layer")

(output / "Sources").mkdir(parents=True, exist_ok=True)
(output / "Tests").mkdir(exist_ok=True)
(output / "Sources/CoreTypes.swift").write_text(
    models + "\npublic enum MiWearProtobuf {\n" + parser + "\n}\n", encoding="utf-8"
)
shutil.copyfile(repo / "ios-app/BandNotes/Services/LauncherMenu.swift", output / "Sources/LauncherMenu.swift")
shutil.copyfile(repo / "ios-app/Tests/LauncherMenuTests.swift", output / "Tests/LauncherMenuTests.swift")
shutil.copyfile(repo / "ios-app/BandNotes/Services/CompanionProfile.swift", output / "Sources/CompanionProfile.swift")
shutil.copyfile(repo / "ios-app/Tests/CompanionProfileTests.swift", output / "Tests/CompanionProfileTests.swift")
shutil.copyfile(repo / "ios-app/BandNotes/Services/BandNotesWatchface.swift", output / "Sources/BandNotesWatchface.swift")
shutil.copyfile(repo / "ios-app/Tests/WatchfaceProtocolTests.swift", output / "Tests/WatchfaceProtocolTests.swift")
shutil.copyfile(repo / "ios-app/BandNotes/Services/FaceReaderContainer.swift", output / "Sources/FaceReaderContainer.swift")
shutil.copyfile(repo / "ios-app/Tests/FaceReaderContainerTests.swift", output / "Tests/FaceReaderContainerTests.swift")
(output / "Package.swift").write_text('''// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "BandNotesMenuChecks",
    targets: [
        .target(name: "BandNotes", path: "Sources"),
        .testTarget(name: "BandNotesTests", dependencies: ["BandNotes"], path: "Tests")
    ],
    swiftLanguageVersions: [.v5]
)
''', encoding="utf-8")
print("Staged production menu code and tests:", output)
