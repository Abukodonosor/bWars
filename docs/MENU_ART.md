# Main menu art slot

The main menu draws its own procedural look (night sky, silhouettes,
mutation emblem). Drop any of these optional files into
`client/assets/ui/` to replace parts of it. That is all you need to do:
the menu reads them at runtime with `Image.load_from_file`, so there is
no import step and no scene to edit. Each name may end in `.png`, `.jpg`
or `.webp`. Remove a file to get the procedural look back.

| File | Size | What it does |
| --- | --- | --- |
| `menu_bg` | 1920x1080 (16:9), opaque | Full-screen background. Scaled to cover the window (aspect kept, centred, edges cropped) under a soft dark gradient that keeps the title, buttons and tips readable. Replaces the procedural sky, silhouettes and mist; fireflies stay. |
| `menu_logo` | 1200x300, transparent PNG | Replaces the gold BUG WARS text title (and hides the emblem). Scaled down to fit the title column, aspect kept. |
| `menu_hero` | 1200x1400, transparent PNG | Shown on the right side at 80 percent of the window height, aspect kept, with a soft shadow. |

Keep the left third of `menu_bg` calm and darkish: the title and buttons
sit there. The layout is checked from 1280x720 to 2560x1440.

Exports: files read this way are not part of the project's import
pipeline. For an exported build, add `assets/ui/menu_*` to the export
preset's non-resource include filter if you want the art shipped.
