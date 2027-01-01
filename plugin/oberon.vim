" Minimal Vim plugin for Oberon projects.

if exists('g:loaded_oberon')
  finish
endif
let g:loaded_oberon = 1

let g:oberon_highlight_keywords = get(g:, 'oberon_highlight_keywords', 1)
let g:oberon_completion = get(g:, 'oberon_completion', 1)
let g:oberon_tree_autoopen = get(g:, 'oberon_tree_autoopen', 0)
let g:oberon_tree_width = get(g:, 'oberon_tree_width', 32)
let g:oberon_graph_max_blocks = get(g:, 'oberon_graph_max_blocks', 20)
let g:oberon_graph_ascii = get(g:, 'oberon_graph_ascii', 0)
let g:oberon_graph_engine = get(g:, 'oberon_graph_engine', 'auto')
let g:oberon_graph_debounce = get(g:, 'oberon_graph_debounce', 250)
let g:oberon_format_width = get(g:, 'oberon_format_width', 80)

augroup oberon
  autocmd!
  autocmd BufRead,BufNewFile *.obn,*.ob2 call oberon#setup#DetectFileType(0)
  autocmd BufRead,BufNewFile *.mod,*.Mod,*.MOD call oberon#setup#DetectFileType(1)
  autocmd FileType oberon call oberon#setup#FileType()
  autocmd BufWritePost *.obn,*.mod,*.Mod,*.ob2 call oberon#setup#BufferWritten(expand('<abuf>'))
  autocmd TextChanged,TextChangedI,TextChangedP * call oberon#architect#NotifyChange(expand('<abuf>'))
  autocmd DirChanged * call oberon#setup#Refresh()
augroup END

command! OberonHighlightToggle call oberon#setup#ToggleHighlight()
command! OberonCompletionToggle call oberon#setup#ToggleCompletion()
command! OberonTree call oberon#tree#Open()
command! OberonTreeToggle call oberon#tree#Toggle()
command! OberonGraph call oberon#graph#Open()
command! OberonGraphHere call oberon#graph#OpenHere()
command! -range OberonArchitect call oberon#architect#Run(<line1>, <line2>, <range>)
command! OberonRefresh call oberon#setup#Refresh()
command! OberonFormat call oberon#format#Command()
command! -range OberonCommentToggle call oberon#comment#Toggle(<line1>, <line2>)
