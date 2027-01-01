
**Decision**: Redeclare `helpContent`, `effectiveHelpContent`,
`hostsOwnScroll`, and `searchKeywords` directly on this class instead of
relying on `ComposableSettingsPanel`'s protocol-extension defaults.
(AppKit source.)
**Rationale**: Per the source's own comment, "a protocol extension's default
is bound at the point of conformance — this class — and a subclass property
that merely shadows it is invisible through the `any ComposableSettingsPanel`
the split holds." Redeclaring these as `open` members means an overriding
subclass's value is reached through class-based dynamic dispatch instead of
being silently skipped behind the existential.
**Approved**: pending

**Decision**: Give `hostingView(for:)`'s `NSHostingView` `sizingOptions =
[.intrinsicContentSize]` instead of AppKit's `.standardBounds` default.
(AppKit source.)
**Rationale**: Per the source's own comment, `.standardBounds` "installs
required min- and max-size constraints derived from the SwiftUI content's
own sizing," and because the detail pane pins a panel to its edges, those
constraints become the settings window's own — "a panel whose content is a
stack of cards has a finite ideal height, and selecting it collapsed the
window to that height and held it there." Restricting to
`.intrinsicContentSize` keeps that sizing a hugging-priority preference
(still read by `PanelScrollView`'s document, so oversized content scrolls)
rather than a hard limit, so "panel content never sizes this window; the
window sizes the panel." (See **hosting-view-sizing-options** and the
Appearance › Min/Max size and Edge Cases › Oversized hosted content
entries, which point back here rather than repeating this rationale.)
**Approved**: pending

**Decision**: Host content the detail pane scrolls (the default) in a
`WidthFittingHostingView`, whose intrinsic height is the SwiftUI content's
height at the view's current width, measured with its
`NSHostingController`'s `sizeThatFits(in:)`; content that scrolls itself
(`hostingView(for:scrollsItself: true)`, a `hostsOwnScroll` panel's `List`)
keeps the plain `NSHostingView`.
**Rationale**: An `NSHostingView`'s intrinsic size is the content's ideal
size, every line unwrapped, so in a narrow pane or at a large text size
wrapped text was taller than the view and SwiftUI spilled it past the top
edge: the Gmail panel's first heading was cut off where no scrolling could
reach it. Measuring at the real width lets `PanelScrollView`'s document grow
to the wrapped height and scroll to the last line. The view still carries
no size constraints, only an intrinsic size, so the window still sizes the
panel. The controller has no sizing options: `.preferredContentSize` adds
width and height constraints at priority 501, above a window's 500 hold on
its size, so the unwrapped ideal width could widen the window. A change in
the content's own size, reported by `onGeometryChange` inside the root, is
the signal to measure again.
**Approved**: pending

**Decision**: Carry the sidebar subtitle as an observable optional field on
the descriptor, beside its title, rather than as a computed property on the
panel.
**Rationale**: The descriptor is already where the sidebar reads each row's
metadata, and the settings panel list already observes it, so a subtitle
there reaches the row the same way a title change does: the list rebuilds
its rows when either changes. A computed property on the panel would give
the list nothing to observe, so a changed subtitle would not show until
something else rebuilt the rows. Making it optional and none by default keeps
every existing panel drawing its row as the title alone.
**Approved**: pending
