
- **Data collected**: None. The lock file holds no data; it is opened only to be locked, and its content is never read or written.
- **Storage**: An empty file, mode 0600, in the shared account store's directory under Application Support.
- **Transmission**: None; the lock never leaves the device.
- **Retention**: The file is never deleted by the lock; it persists, empty, between runs.

