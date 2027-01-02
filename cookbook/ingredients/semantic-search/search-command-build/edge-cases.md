
- **Two builds into one `--out`**: each gathers in a folder of its own beside `--out`, and the last to put its directory in place is what stays. Two that do so at the same moment can make one of them fail.
- **A build stopped while it puts the directory in place**: the earlier directory is moved aside first, so for that moment `--out` is not there. Ctrl-C puts it back, and the script then ends with no object printed. A process killed in that moment, or interrupted again as it puts the directory back, leaves it as `earlier` in a hidden folder beside `--out`.
- **A SwiftLint error in the SDK's code**: the SDK project runs SwiftLint in a build phase of its own, which does not read `DISABLE_SWIFTLINT`, so on a machine that has `swiftlint` such an error fails the build.
- **A `VERSION` changed after the build**: check 4 fails until the command is built again.
- **A bundle whose name is 15 bytes or shorter**: the compiler may keep so short a name inside the instructions, where gathers-bundles does not find it. No bundle the command reads has one.

