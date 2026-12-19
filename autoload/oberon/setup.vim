" Filetype setup and command integration.

function! oberon#setup#FileType() abort
  call oberon#completion#InstallBuffer()
  if get(g:, 'oberon_highlight_keywords', 1)
    call oberon#setup#EnableHighlight()
  else
    call oberon#setup#DisableHighlight()
  endif
  if get(g:, 'oberon_tree_autoopen', 0)
    call oberon#tree#Open()
  endif
endfunction

function! oberon#setup#EnableHighlight() abort
  if get(b:, 'oberon_highlight_enabled', 0)
    return
  endif
  let b:oberon_highlight_enabled = 1
  if !exists('b:current_syntax') || b:current_syntax ==# 'oberon'
    unlet! b:current_syntax
    runtime! syntax/oberon.vim
  endif
endfunction

function! oberon#setup#DisableHighlight() abort
  let b:oberon_highlight_enabled = 0
  if get(b:, 'current_syntax', '') ==# 'oberon'
    silent! syntax clear oberonKeyword
    unlet! b:current_syntax
  endif
endfunction

function! oberon#setup#ToggleHighlight() abort
  let g:oberon_highlight_keywords = !get(g:, 'oberon_highlight_keywords', 1)
  for info in getbufinfo({'bufloaded': 1})
    if getbufvar(info.bufnr, '&filetype') ==# 'oberon'
      call setbufvar(info.bufnr, 'oberon_highlight_enabled', 0)
      if g:oberon_highlight_keywords
        call win_execute(bufwinid(info.bufnr), 'call oberon#setup#EnableHighlight()')
      else
        call win_execute(bufwinid(info.bufnr), 'call oberon#setup#DisableHighlight()')
      endif
    endif
  endfor
endfunction

function! oberon#setup#ToggleCompletion() abort
  if get(g:, 'oberon_completion', 1)
    call oberon#completion#Disable()
  else
    call oberon#completion#Enable()
  endif
endfunction

function! oberon#setup#BufferWritten(bufnr) abort
  let bufnr = str2nr(a:bufnr)
  if getbufvar(bufnr, '&filetype') !=# 'oberon'
    return
  endif
  call oberon#index#Clear()
  call oberon#tree#Refresh()
endfunction

function! oberon#setup#Refresh() abort
  call oberon#index#Clear()
  call oberon#tree#Refresh()
endfunction
