
```
host app process                       host daemon process
  ActivityHostNames                      ActivityHostNames
        |                                      |
        v                                      v
  TriggerRowPresenter                    UsageCollector
    explanation(for:names:)                init(names:...)
    advice(for:permission:names:)              |
        |                                      +--> os log, under logSubsystem
        v                                      +--> stderr, "<daemonName>: ..."
  text in the tracking settings
```

The host defines the value once, in code both of its processes compile, so the two cannot disagree.

