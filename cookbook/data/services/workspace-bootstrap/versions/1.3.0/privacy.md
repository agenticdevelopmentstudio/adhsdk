
- **Data collected**: None by this component. It reads the caller's workspace list (slug, name, type, ecosystem ids), workspace preference slug, feature rows and the feature catalog from the backend.
- **Storage**: None. The mapped result is returned to the caller and not stored here.
- **Transmission**: One authenticated GET to the backend; the slug travels in the path, and credentials travel as the shared auth layer sends them.
- **Retention**: None in this component; retention is the caller's cache policy.

