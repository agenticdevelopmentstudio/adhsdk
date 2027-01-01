
| Name | rdid | Role | Required | Configuration |
|---|---|---|---|---|
| AlertAndDialog | [adhsdk.recipe.alert-and-dialog](cookbook:550f00f7-bfb2-415e-9b15-bd5dce015500) | The modal `Dialog` shell | yes | modal semantics; fixed size (Layout) |
| UnsavedChangesAlert | [adhsdk.ingredient.ui.components.overlays.unsaved-changes-alert](cookbook:9e36a0ef-67ef-485d-8ace-68886add841c) | The "Discard unsaved changes?" confirm on a dirty exit | yes | Discard / Stay, Stay focused |
| DeleteEntitySection | [adhsdk.recipe.adh.hub.admin.delete-entity-section](cookbook:96bc198e-c726-476a-bc4a-ddc1d5c0c2f8) | The Delete control in the Danger zone section | no | the record's noun and name |

Composed shared primitives without their own recipes: `Button` (footer and
section controls) and the theme's section-list row style.

