
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| Plugin manager | plugin manager | — (required) | Supplies the available templates, each template's fields and the plugin load failures. |
| `"aiplugin.configurations"` | list of provider configurations (settings key) | `[]` | The configurations the panel lists, adds to, renames and removes from (owned by the plugin runtime). |
| Per-configuration field and model settings | text settings | the template's defaults | What each editor row reads and writes, through the plugin runtime's configuration store. |
| Registry options | `ModelRegistryPanelOptions` (optional) | none | `registry` (the model registry), `roleNotes` (role id to an extra line on the Roles page) and `emptyMessage` (the empty state's body). With none the panel is unchanged (`providers-registry-options`). |
| `models_panel_selected_id` | text setting in the host's defaults | `""` | The selected configuration in registry mode; per app, not per machine (`providers-backing-selection`). |
