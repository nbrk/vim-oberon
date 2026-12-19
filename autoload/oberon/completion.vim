" Qualified identifier completion for exported module declarations.

function! s:InCommentOrString() abort
  let current_line = line('.')
  let current_column = col('.') - 1
  let depth = 0
  for line_nr in range(1, current_line)
    let line = getline(line_nr)
    let limit = line_nr == current_line ? current_column : strlen(line)
    let index = 0
    while index < limit
      if strpart(line, index, 2) ==# '(*'
        let depth += 1
        let index += 2
      elseif strpart(line, index, 2) ==# '*)'
        if depth > 0
          let depth -= 1
        endif
        let index += 2
      elseif line[index] ==# '"' && depth == 0
        let close = stridx(line, '"', index + 1)
        if close < 0 || close >= limit
          return 1
        endif
        let index = close + 1
      else
        let index += 1
      endif
    endwhile
  endfor
  return depth > 0
endfunction

function! s:Context() abort
  let line = getline('.')
  let column = col('.') - 1
  let start = column
  while start > 0 && line[start - 1] =~# '[A-Za-z0-9_]'
    let start -= 1
  endwhile
  if start == 0 || line[start - 1] !=# '.'
    return {'qualifier': '', 'start': column}
  endif
  let dot = start - 1
  let qualifier_start = dot
  while qualifier_start > 0 && line[qualifier_start - 1] =~# '[A-Za-z0-9_]'
    let qualifier_start -= 1
  endwhile
  let qualifier = strpart(line, qualifier_start, dot - qualifier_start)
  if qualifier !~# '\m^[A-Za-z][A-Za-z0-9_]*$'
    return {'qualifier': '', 'start': column}
  endif
  return {'qualifier': qualifier, 'start': start}
endfunction

function! oberon#completion#Matches(qualifier) abort
  let items = []
  if empty(oberon#index#ImportedModule(bufnr('%'), a:qualifier))
    return items
  endif
  for declaration in oberon#index#Exports(bufnr('%'), a:qualifier)
    call add(items, {
          \ 'word': declaration.name,
          \ 'menu': declaration.kind,
          \ 'kind': declaration.kind[0],
          \ 'dup': 0})
  endfor
  return items
endfunction

function! oberon#completion#Complete(findstart, base) abort
  if a:findstart
    let context = s:Context()
    if s:InCommentOrString()
      return -3
    endif
    if empty(context.qualifier)
      return col('.') - 1
    endif
    return context.start
  endif
  if s:InCommentOrString()
    return []
  endif
  let context = s:Context()
  if empty(context.qualifier)
    return []
  endif
  let items = oberon#completion#Matches(context.qualifier)
  if empty(a:base)
    return items
  endif
  return filter(items, 'stridx(v:val.word, a:base) == 0')
endfunction

function! oberon#completion#Dot() abort
  if get(g:, 'oberon_completion', 1) && !s:InCommentOrString()
    let line = getline('.')
    let column = col('.') - 1
    if column > 0 && line[column - 1] =~# '[A-Za-z0-9_]'
      let start = column
      while start > 0 && line[start - 1] =~# '[A-Za-z0-9_]'
        let start -= 1
      endwhile
      let qualifier = strpart(line, start, column - start)
      let module = oberon#index#ImportedModule(bufnr('%'), qualifier)
      if !empty(module) && !empty(oberon#index#ModuleData(module))
        return ".\<C-X>\<C-O>"
      endif
    endif
  endif
  return '.'
endfunction

function! oberon#completion#Enable() abort
  let g:oberon_completion = 1
  call oberon#completion#Install()
endfunction

function! oberon#completion#Disable() abort
  let g:oberon_completion = 0
  call oberon#completion#Uninstall()
endfunction

function! oberon#completion#InstallBuffer() abort
  if &filetype !=# 'oberon'
    return
  endif
  setlocal omnifunc=oberon#completion#Complete
  if get(g:, 'oberon_completion', 1)
    if !exists('b:oberon_dot_map')
      inoremap <buffer> <expr> . oberon#completion#Dot()
      let b:oberon_dot_map = 1
    endif
  else
    call oberon#completion#UninstallBuffer()
  endif
endfunction

function! oberon#completion#UninstallBuffer() abort
  if exists('b:oberon_dot_map')
    silent! iunmap <buffer> .
    unlet b:oberon_dot_map
  endif
endfunction

function! oberon#completion#Install() abort
  for info in getbufinfo({'bufloaded': 1})
    if getbufvar(info.bufnr, '&filetype') !=# 'oberon'
      continue
    endif
    let winid = bufwinid(info.bufnr)
    if winid > 0
      call win_execute(winid, 'call oberon#completion#InstallBuffer()')
    endif
  endfor
endfunction

function! oberon#completion#Uninstall() abort
  for info in getbufinfo({'bufloaded': 1})
    if getbufvar(info.bufnr, '&filetype') !=# 'oberon'
      continue
    endif
    let winid = bufwinid(info.bufnr)
    if winid > 0
      call win_execute(winid, 'call oberon#completion#UninstallBuffer()')
    endif
  endfor
endfunction
