
- **Role/trait**: Every tab, a title tab or a hosted item, exposes itself
  as a single accessibility element with a button role and the identifier
  `tab-bar.select.<scope>`, which stops its subviews from being separately
  exposed (**tab-button-is-accessible-element**,
  **hosted-item-is-a-tab-button**). The bar itself sets no role of its own.
- **Label requirements**: A title tab exposes its title text via its
  accessibility title (**tab-button-title-updates-accessibility**); its
  close button carries its own identifier (`tab-bar.close.<uuid>`, distinct
  per tab since several bars can be on screen at once) and the description
  "Close Tab", and is the sole entry the tab button republishes as its
  accessibility children once it becomes its own element
  (**close-button-republished-as-sole-child**). A hosted item's title is
  the first non-empty visible label in its content, and every subview of the
  content is republished as its children, so its labels are still read and
  its own close button still pressed (**hosted-item-is-a-tab-button**).
- **Announce state changes**: A tab button's highlighted-state change
  updates that button's own accessibility value on every change, whether it
  originates from a click or from a caller setting the selection
  (**tab-button-highlight-updates-accessibility-value**) — so, unlike a
  purely click-driven implementation, this concept's own value updates are
  consistent for both origins. No accessibility notification is posted
  anywhere in this concept when the active tab changes; a screen-reader
  user whose cursor is positioned elsewhere is not told that a different
  tab became selected — the update relies entirely on the moved focus
  element's own accessibility value being read if and when the cursor lands
  there.
- **Keyboard / assistive-technology navigation**: Every tab takes the
  keyboard focus from the key-view loop while the platform's full keyboard
  access setting is on, and Tab passes over it while that setting is off,
  as it passes over any other button; it draws a focus ring while it has it, and is
  selected by Space or Return as a focused button is pressed, the focus
  on that tab afterwards unless the host moves it into the chosen content; an
  assistive-technology press selects it as a click does. A click never
  gives a tab the focus, so selecting a tab with the pointer leaves the
  focus in the pane the user was typing into (**tab-takes-keyboard-focus**).
- **Minimum tap target**: The close button's hit area is a fixed
  `14×14pt`; the rest of the tab button (background, label) is clickable
  everywhere outside that frame. This is a pointer-driven desktop concept;
  the `44×44pt` (phone) / `48×48dp` (Android) touch-target minimums do not
  apply directly here and instead inform the touch-platform translations in
  Platform Notes.

