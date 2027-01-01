
- **Data collected**: None by the component.
- **Storage**: None. The browser's image cache applies.
- **Transmission**: The browser requests the image from whatever URL `src` holds; the component does not choose or alter it. The site renderer adapter passes the URL that `resolveFileRef` returns: a site file mapped through its file table, or a reference that passed `isSafeFileRef` and is an `https:` URL, passed as is.
- **Retention**: None.

