
| ID | Requirements | Input (dock, menu bar), action | Expected |
|----|-------------|-------|----------|
| gm-001 | switch-defaults | nothing stored | (on, on) |
| gm-002 | at-least-one | (on, on), Dock off | (off, on) |
| gm-003 | at-least-one | (on, on), menu bar off | (on, off) |
| gm-004 | at-least-one | (on, off), Dock off | (off, on) |
| gm-005 | at-least-one | (off, on), menu bar off | (on, off) |
| gm-006 | at-least-one | (off, on), Dock on | (on, on) |
| gm-007 | switches-kept | stored (off, off) | (off, on) |
| gm-008 | icon-default | stored `gone` | first icon |
