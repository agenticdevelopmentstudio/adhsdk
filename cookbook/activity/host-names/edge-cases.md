
- **A name that is empty**: the value takes it as given and the texts read wrongly. The names are constants of the host, so a wrong one is a mistake in the host's code, and the value does not check for it.
- **The app and its daemon pass different values**: each process shows the names it was given. The module cannot see the other process, so the host keeps the value in code both compile.
- **The daemon is not inside the app bundle**: the advice after a refusal says the app's entry covers the daemon, which holds only for a daemon shipped inside the app. A host built another way needs different advice.

