
A script reads the provider names, models and non-secret settings the user can
see in Settings. Secret fields (API keys and tokens, kept in the Keychain) are
refused on read and write, so no script can take a credential out of the app
or put one in. Nothing is transmitted.
