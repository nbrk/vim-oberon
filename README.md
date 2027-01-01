# vim-oberon

A small Vim plugin for Oberon projects. It uses only built-in Vim features
and does not require external plugins.

## Features

- Toggleable keyword highlighting using bold style only, without colors.
- A sidebar tree of all discovered modules with exported and private
  declarations. Exported declarations are shown immediately; private
  declarations are placed in a collapsible group. Procedure parameters are
  listed on separate indented lines.
- A navigable module dependency diagram. Modules are grouped into pages by
  connected components and dependency levels, cycles are collapsed into
  strongly connected components, and unresolved imports are collected on an
  External page.
- Completion of exported identifiers after `module.`. By default, the menu
  opens automatically after a dot; invoke it manually with `CTRL-X CTRL-O`.
- Toggling Oberon block comments for the current line or a selected range.
- Formatting Oberon-07/Oberon-2 modules with configurable line width and a
  safe no-change policy for invalid input. Indentation and declaration
  alignment use TAB characters.
- Support for `.obn`, `.Mod`, `.mod`, and `.ob2` files.

## Installation

Add the plugin directory to `runtimepath`, for example:

```vim
set rtp+=/path/to/vim-oberon
```

To load filetype detection and syntax highlighting automatically, enable
`filetype on` and `syntax on`.

## Settings

```vim
let g:oberon_highlight_keywords = 1
let g:oberon_completion = 1
let g:oberon_tree_autoopen = 0
let g:oberon_tree_width = 32
let g:oberon_graph_max_blocks = 20
let g:oberon_graph_ascii = 0
let g:oberon_graph_engine = 'auto'
let g:oberon_graph_debounce = 250
let g:oberon_format_width = 80
```

`g:oberon_tree_autoopen = 1` opens the tree when entering an Oberon buffer.
`g:oberon_graph_max_blocks` controls how many blocks a diagram page shows
before collapsing levels into groups. `g:oberon_graph_ascii = 1` forces ASCII
borders and arrows. `g:oberon_graph_engine` selects the layout engine:
`auto` uses Graphviz when `dot` is available and falls back to the built-in
text renderer otherwise, `graphviz` requests Graphviz, and `legacy` forces the
built-in renderer. `g:oberon_graph_debounce` sets the live sketch refresh
delay in milliseconds. `g:oberon_format_width` sets the preferred formatter
width; `b:oberon_format_width` overrides it for one buffer. Oberon buffers
use TAB indentation (`noexpandtab`) and do not override `tabstop` or
`shiftwidth`.

## Commands

- `:OberonHighlightToggle` — enable or disable keyword highlighting.
- `:OberonCompletionToggle` — enable or disable completion.
- `:OberonTree` — open the sidebar tree.
- `:OberonTreeToggle` — open or close the sidebar tree.
- `:OberonGraph` — open the dependency diagram overview.
- `:OberonGraphHere` — show the current module and its direct dependencies
  and importers up to two hops away.
- `:OberonArchitect` — preview a module sketch and create missing module
  scaffolds in the current directory.
- `:OberonCommentToggle` — comment or uncomment the current line or range.
- `:OberonFormat` — format the current Oberon module. Invalid input leaves the
  buffer unchanged and reports the source position.
- `:OberonRefresh` — rebuild the index, tree, and open diagram.

In the tree, `Enter` or double-click jumps to a declaration, and `za` folds or
unfolds groups. Procedure parameters are shown one per line below the
procedure. Assign `:OberonCommentToggle` to a mapping or use it from visual
mode with `:'<,'>OberonCommentToggle`; no key is bound by default.

Write an architecture sketch using `Module --> Dependency` lines, optionally
under a `Connections:` heading, select the lines in visual mode, and run
`:OberonArchitect`. Without a range the command reads the whole current
buffer. The plugin shows the Graphviz diagram on a temporary preview and asks
whether to implement the modules. The preview opens in a full-screen tab, and
closing it returns to the sketch. Choose `Edit` to keep the preview open:
changes in the sketch refresh the diagram after a short debounce, and `a`/`d`
in the preview add or remove `Module --> Dependency` connections. Press `y`
to create missing `.mod` files in the current directory or `n` to close the
preview. Existing modules with any supported extension are left untouched;
the new modules contain an `IMPORT` clause for their dependencies.
Self-imports and import cycles are rejected.

In the diagram, `Enter` or double-click follows the selected page, level group,
cycle, portal, or module. `Backspace` returns to the previous diagram page, and
`q` closes the diagram. On a module page, `a` on a module block adds an
`IMPORT`, and `d` on a line under `Connections:` removes it. Changes are written
to the module buffer (and saved immediately when the buffer was clean). Graphviz
supplies the layout for module pages and the architecture sketch; the built-in
renderer remains available as a fallback. `OberonGraphHere` places the current
module in a two-hop neighbourhood. Pages larger than
`g:oberon_graph_max_blocks` first show level groups; entering a group shows
its modules and links to modules on other pages.

## Formatting on Save

Formatting on save is opt-in. Add a `BufWritePre` autocommand to format Oberon
files before Vim writes them:

```vim
augroup oberon_format_on_save
  autocmd!
  autocmd BufWritePre *.obn,*.Mod,*.mod,*.ob2 OberonFormat
augroup END
```

`:OberonFormat` is a no-op outside Oberon buffers. If the module cannot be
parsed, the buffer is left unchanged, the error position is reported, and the
save still completes. The formatter indents with TAB characters and aligns
consecutive `CONST`, `TYPE`, and `VAR` declarations, as well as consecutive
record fields, with TABs at `:` and `=`. Top-level module entities (`IMPORT`,
`EXPORT`, declarations, procedures) are indented by one TAB; `MODULE`, the
module's `BEGIN`, and the closing `END` stay in column one, while statements in
the module body are indented by one TAB. Redundant parentheses are removed, as
are optional trailing semicolons from statements and record fields.

## Module Discovery

The plugin follows OBNC search rules: it first searches the current directory
and directories in `OBNC_IMPORT_PATH`, then first-level subdirectories. A
subdirectory is considered when the module name starts with the subdirectory
name followed by an uppercase letter. Extensions are checked in the order
`.obn`, `.Mod`, `.mod`, `.ob2`.

The index is updated when an Oberon file is saved, when the working directory
changes, and when `:OberonRefresh` is run. Open buffers use their current
contents.

## Testing

Vim and OBNC (`obnc`) are required:

```sh
make test
```

`make test-obnc` verifies that the fixtures compile with real OBNC;
`make test-vim` runs the plugin's headless tests.

## Author

Nikolay Burkov <nbrk@linklevel.net>

## License

BSD 3-Clause License. See [LICENSE](LICENSE).
