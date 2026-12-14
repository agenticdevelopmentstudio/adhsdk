
The rule for a dialog that takes the reader through steps, such as a "New
site" wizard. It sits beside
[adhsdk.ingredient.ui.blocks.create-resource-dialog](cookbook:9f87b4cd-f3a0-482b-830d-c1482ed51bbe):
a create that fits one form uses that dialog; a create that needs choices
made in order (a template, then its layout, then the details) uses this one.
Both are modals over the stack, and both obey the stack's create-in-modal
rule
([adhsdk.recipe.ui.blocks.hierarchical-topic-detail](cookbook:0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8)):
the stack does not move while the dialog is open, and a create ends by
selecting the new record.

The dialog keeps one size and one footer across every step, so the buttons
never move under the reader's pointer, and it lists only the steps that
apply to the choices made so far.

