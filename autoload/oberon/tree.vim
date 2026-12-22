" Side tree for browsing Oberon modules and declarations.

let s:buffer_name = '[Oberon Tree]'

function! s:TreeWindow() abort
  for info in getwininfo()
    if getbufvar(info.bufnr, 'oberon_tree', 0)
      return info.winid
    endif
  endfor
  return 0
endfunction

function! s:ModuleLabel(name, declarations) abort
  let exports = len(filter(copy(a:declarations), 'v:val.exported'))
  return a:name . ' (' . exports . ')'
endfunction

function! s:DeclarationLabel(declaration, indent) abort
  return a:indent . a:declaration.kind . ' ' . a:declaration.name
endfunction

function! s:ParameterLabel(parameter, indent) abort
  let mode = a:parameter.mode ? 'VAR ' : ''
  return a:indent . mode . a:parameter.name . ' : ' . a:parameter.type
endfunction

function! s:CaptureState() abort
  let state = {}
  for item in get(b:, 'oberon_tree_items', [])
    if item.kind ==# 'module' || item.kind ==# 'private'
      let state[item.key] = foldclosed(item.line) >= 0
    endif
  endfor
  let cursor_line = line('.')
  let cursor_key = ''
  for item in get(b:, 'oberon_tree_items', [])
    if item.line == cursor_line
      let cursor_key = item.key
      break
    endif
  endfor
  return {'folds': state, 'cursor_key': cursor_key}
endfunction

function! s:AddLine(lines, items, ranges, text, item) abort
  call add(a:lines, a:text)
  let line = len(a:lines)
  let a:item.line = line
  call add(a:items, a:item)
endfunction

function! s:AddDeclaration(lines, items, module, file, declaration, indent) abort
  let item = {
        \ 'key': 'decl:' . a:module . ':' . a:declaration.line . ':' . a:declaration.name,
        \ 'kind': 'declaration', 'module': a:module, 'file': a:file,
        \ 'lnum': a:declaration.line, 'col': a:declaration.col}
  call s:AddLine(a:lines, a:items, [], s:DeclarationLabel(a:declaration, a:indent), item)

  for parameter in get(a:declaration, 'params', [])
    let parameter_item = {
          \ 'key': 'param:' . a:module . ':' . parameter.line . ':' . parameter.name,
          \ 'kind': 'parameter', 'module': a:module, 'file': a:file,
          \ 'lnum': parameter.line, 'col': parameter.col}
    call s:AddLine(a:lines, a:items, [],
          \ s:ParameterLabel(parameter, a:indent . '  '), parameter_item)
  endfor
endfunction

function! s:Build() abort
  let winid = s:TreeWindow()
  if winid == 0
    return
  endif
  let current = win_getid()
  call win_gotoid(winid)
  let previous = s:CaptureState()
  let lines = []
  let items = []
  let private_ranges = []
  let module_ranges = []

  for module in oberon#index#ModuleNames()
    let data = oberon#index#ModuleData(module)
    let declarations = get(data, 'declarations', [])
    let module_start = len(lines) + 1
    let module_item = {
          \ 'key': 'module:' . module, 'kind': 'module', 'module': module,
          \ 'file': get(data, 'file', ''), 'lnum': 1, 'col': 1}
    call s:AddLine(lines, items, [], s:ModuleLabel(module, declarations), module_item)

    let exported = filter(copy(declarations), 'v:val.exported')
    for declaration in exported
      call s:AddDeclaration(lines, items, module, get(data, 'file', ''),
            \ declaration, '  ')
    endfor

    let private = filter(copy(declarations), '!v:val.exported')
    if !empty(private)
      let private_start = len(lines) + 1
      let private_item = {
            \ 'key': 'private:' . module, 'kind': 'private', 'module': module,
            \ 'file': get(data, 'file', ''), 'lnum': 1, 'col': 1}
      call s:AddLine(lines, items, [], '  Private (' . len(private) . ')', private_item)
      for declaration in private
        call s:AddDeclaration(lines, items, module, get(data, 'file', ''),
              \ declaration, '      ')
      endfor
      call add(private_ranges, {'start': private_start, 'end': len(lines), 'key': private_item.key})
    endif
    call add(module_ranges, {'start': module_start, 'end': len(lines), 'key': module_item.key})
  endfor

  setlocal modifiable
  silent %delete _
  call setline(1, lines)
  let b:oberon_tree_items = items
  setlocal nomodifiable

  let b:oberon_tree_fold_ranges = {'private': private_ranges, 'module': module_ranges}
  let b:oberon_tree_state = previous.folds

  call s:ApplyFolds(previous)
  if !empty(previous.cursor_key)
    call s:RestoreCursor(previous.cursor_key)
  endif
  if current != winid
    call win_gotoid(current)
  endif
endfunction

function! s:ApplyFolds(previous) abort
  setlocal foldmethod=manual foldminlines=0 foldenable
  silent! normal! zE

  for range in b:oberon_tree_fold_ranges.private
    execute range.start . ',' . range.end . 'fold'
  endfor
  for range in b:oberon_tree_fold_ranges.module
    execute range.start . ',' . range.end . 'fold'
  endfor
  setlocal foldlevel=99

  let close_private = []
  let close_modules = []
  for range in b:oberon_tree_fold_ranges.private
    let closed = get(a:previous.folds, range.key, 1)
    if closed
      call add(close_private, range.start)
    endif
  endfor
  for range in b:oberon_tree_fold_ranges.module
    let closed = get(a:previous.folds, range.key, 1)
    if closed
      call add(close_modules, range.start)
    endif
  endfor

  for line in close_private + close_modules
    call cursor(line, 1)
    silent! normal! zc
  endfor
endfunction

function! s:RestoreCursor(key) abort
  for item in b:oberon_tree_items
    if item.key ==# a:key
      call cursor(item.line, 1)
      return
    endif
  endfor
  call cursor(1, 1)
endfunction

function! s:FindSourceWindow() abort
  for info in getwininfo()
    if info.winid != s:TreeWindow() && info.tabnr == tabpagenr()
      return info.winid
    endif
  endfor
  return 0
endfunction

function! oberon#tree#Activate() abort
  if !exists('b:oberon_tree_items')
    return
  endif
  let line = line('.')
  let item = {}
  for candidate in b:oberon_tree_items
    if candidate.line == line
      let item = candidate
      break
    endif
  endfor
  if empty(item)
    return
  endif
  if item.kind ==# 'module' || item.kind ==# 'private'
    silent! normal! za
    return
  endif

  let source = s:FindSourceWindow()
  if source == 0
    wincmd p
    let source = s:TreeWindow()
  endif
  if source == 0
    return
  endif
  call win_gotoid(source)
  if !empty(item.file)
    execute 'edit ' . fnameescape(item.file)
  endif
  call cursor(item.lnum, item.col)
  silent! normal! zv
endfunction

function! s:ConfigureBuffer() abort
  setlocal buftype=nofile
  setlocal bufhidden=hide
  setlocal noswapfile
  setlocal nobuflisted
  setlocal nowrap
  setlocal cursorline
  setlocal foldmethod=manual
  setlocal foldminlines=0
  setlocal foldenable
  let b:oberon_tree = 1
  nnoremap <buffer> <silent> <CR> :call oberon#tree#Activate()<CR>
  nnoremap <buffer> <silent> <2-LeftMouse> :call oberon#tree#Activate()<CR>
endfunction

function! oberon#tree#Open() abort
  let winid = s:TreeWindow()
  if winid != 0
    call win_gotoid(winid)
  else
    let source = win_getid()
    execute 'botright vertical ' . get(g:, 'oberon_tree_width', 32) . 'split ' . fnameescape(s:buffer_name)
    call s:ConfigureBuffer()
    if source != 0
      call win_gotoid(source)
    endif
  endif
  call oberon#tree#Refresh()
endfunction

function! oberon#tree#Toggle() abort
  if s:TreeWindow() != 0
    call win_gotoid(s:TreeWindow())
    close
  else
    call oberon#tree#Open()
  endif
endfunction

function! oberon#tree#Refresh() abort
  if s:TreeWindow() == 0
    return
  endif
  call s:Build()
endfunction

function! oberon#tree#IsOpen() abort
  return s:TreeWindow() != 0
endfunction
