
The activity code is shared: any app can embed it, and it runs in two of that app's processes, the app itself and its background daemon. Some of what it writes names those two programs: the notes under the tracking settings' rows, the advice after a permission request, and the daemon's log lines. Host Names is the one value that carries those names from the host into the activity code, so the shared code names no app of its own.

Use it wherever activity code writes a name that a person or a log filter reads. The host builds one value and passes the same one to every part listed below.

