
- **Data collected**: None. Show Page Source writes the front page's HTML to a
  `.txt` file in the process's temporary folder.
- **Storage**: The page source files live under `<temporary folder>/Page
  Source/`, which the system clears; the user agent choice is written to the
  settings store.
- **Transmission**: Open Page With hands the front page's address to the app
  the person chose. Nothing else leaves the machine.
- **Retention**: Page source files stay until the system clears the temporary
  folder. Empty Caches removes only caches; cookies and local storage stay.
- **Logs**: The log lines name page addresses and the page source file's path
  as public values (Logging).

