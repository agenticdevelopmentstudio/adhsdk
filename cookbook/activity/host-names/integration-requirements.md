
- **one-host-value**: The activity module MUST offer one public value that carries the host app's name, its daemon's name and the daemon's log subsystem, and that a host can build from outside the module.
- **no-default-names**: The value MUST NOT have a default for any of its names: no default argument, no shared instance and no fallback. A part that takes the value MUST NOT default it either, so a host that leaves it out does not compile.
- **explanation-names-daemon**: The note under a row whose state is unknown, and the note under a row that is off but still running, MUST call the daemon by the given daemon name. The other rows' notes name no program.
- **granted-and-unavailable-name-daemon**: The advice after a granted request, and the advice when the daemon did not answer, MUST call the daemon by the given daemon name.
- **refused-names-app-entry**: The advice after a denied or undetermined request MUST tell the person to switch on the entry with the given app name, and MUST say that this entry covers the daemon.
- **never-send-to-daemon-entry**: No advice may tell the person to find or switch on the daemon's name in System Settings, because a daemon that ships inside the app bundle has no row there.
- **not-needed-names-nobody**: The advice for a permission nothing needs yet MUST name neither program.
- **log-under-host-subsystem**: The usage collector MUST log under the given log subsystem.
- **stderr-line-starts-with-daemon**: The line the usage collector writes to standard error for a failed store operation MUST start with the given daemon name and a colon, a failed migration at start included.
- **internal-labels-name-no-app**: A label that only the module sees, such as a dispatch queue's, MUST NOT hold an app's name. It is a constant of the module and is not taken from the host.

