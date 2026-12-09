
The `AI provider` element of the shared scripting dictionary. An AI provider is
one configuration of Settings > AI Providers: a name, the plugin and template
it was made from, the model its chats use and its fields (an endpoint, an API
key, …). A script can list the providers, read and set a provider's name and
model, read a field's label and whether it is secret, read and set a
non-secret field's value, make a provider from one of the application's `AI
provider templates` and delete one. A secret field's value is never read or
written by a script.
