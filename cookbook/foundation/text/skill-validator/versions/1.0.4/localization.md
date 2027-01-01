
The reason strings (`name is required`, `path must be relative` and the rest) are hardcoded English text returned to the caller; the source passes none of them through a localization table, and they are developer-facing diagnostics that mirror the hub's own English messages. A caller that shows one to a user is responsible for localizing it, and a port must keep the English text identical where it compares reasons against the hub.

