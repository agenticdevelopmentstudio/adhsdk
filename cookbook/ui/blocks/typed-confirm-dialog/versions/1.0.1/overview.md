
The type-to-confirm step of a destructive action. A modal asks the reader to
type the record's exact identifier (a slug, a name) before its destructive
button arms, so a delete cannot happen by a stray click or a held Enter. The
caller supplies the title, the description, the value to type, every label,
and the action; the dialog owns the typing, the armed rule, the busy lock, the
failure line and the reset.

It was extracted from the confirm step that
[adhsdk.recipe.adh.hub.admin.delete-entity-section](cookbook:96bc198e-c726-476a-bc4a-ddc1d5c0c2f8)
renders, so a feature can ask the same question without that section's
disclosure. Its first caller outside the hub is the Danger zone of the Sites
settings dialog
([adhsdk.recipe.ui.blocks.settings-dialog](cookbook:3dadb531-590c-421d-910b-7b1363b54a6d)),
where Delete confirms on its own and acts at once. It differs from
[adhsdk.ingredient.ui.blocks.category-delete-dialog](cookbook:0d85c3a1-c754-4d8b-8aab-6565dfee6100)
in that the host there owns `busy` and `error`; here the dialog runs the action
itself and owns both.

