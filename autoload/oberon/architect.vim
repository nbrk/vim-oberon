" Architecture sketch parsing and module scaffolding.

let s:sketch_pattern = '\m^\s*\([A-Za-z][A-Za-z0-9_]*\)\s*\%(-->\|──>\|->\)\s*\([A-Za-z][A-Za-z0-9_]*\)\s*$'
let s:extensions = ['.obn', '.Mod', '.mod', '.ob2']

function! oberon#architect#ParseLines(lines) abort
  let sketch = s:ParseSketch(a:lines, 1)
  if !empty(get(sketch, 'error', ''))
    return sketch
  endif
  let error = s:ValidateGraph(sketch.modules, sketch.edges)
  if !empty(error)
    return extend(sketch, {'error': error})
  endif
  return sketch
endfunction

function! oberon#architect#RenderSpec(spec, lines) abort
  let kept = []
  for line in a:lines
    if line =~# '\m^\s*\([A-Za-z][A-Za-z0-9_]*\)\s*\%(-->\|──>\|->\)\s*\([A-Za-z][A-Za-z0-9_]*\)\s*$'
          \ || line =~# '\m^\s*$' || line =~# '\m^\s*Connections:\s*$'
      call add(kept, line)
    endif
  endfor
  while !empty(kept) && kept[-1] =~# '^\s*$'
    call remove(kept, -1)
  endwhile
  if index(kept, 'Connections:') < 0
    call add(kept, '')
    call add(kept, 'Connections:')
  endif
  for edge in a:spec.edges
    call add(kept, '  ' . edge.source . ' --> ' . edge.target)
  endfor
  return kept
endfunction

function! s:IdentifierError(name, line_number) abort
  if index(oberon#parser#Keywords(), a:name) >= 0
    return 'Oberon architect: line ' . a:line_number . ': "' . a:name . '" is an Oberon keyword'
  endif
  return ''
endfunction

function! s:ParseSketch(lines, start_line) abort
  let modules = []
  let module_set = {}
  let edges = []
  let edge_set = {}
  let line_number = a:start_line - 1
  for line in a:lines
    let line_number += 1
    if line =~# '\m^\s*$' || line =~# '\m^\s*Connections:\s*$'
      continue
    endif
    let match = matchlist(line, s:sketch_pattern)
    if empty(match)
      return {'error': 'Oberon architect: line ' . line_number
            \ . ': expected "Module --> Dependency"'}
    endif
    let source = match[1]
    let target = match[2]
    let error = s:IdentifierError(source, line_number)
    if !empty(error)
      return {'error': error}
    endif
    let error = s:IdentifierError(target, line_number)
    if !empty(error)
      return {'error': error}
    endif
    if source ==# target
      return {'error': 'Oberon architect: line ' . line_number
            \ . ': module ' . source . ' cannot import itself'}
    endif
    for module in [source, target]
      if !has_key(module_set, module)
        let module_set[module] = 1
        call add(modules, module)
      endif
    endfor
    let edge_key = source . "\t" . target
    if !has_key(edge_set, edge_key)
      let edge_set[edge_key] = 1
      call add(edges, {'source': source, 'target': target})
    endif
  endfor
  if empty(modules)
    return {'error': 'Oberon architect: no module connections found'}
  endif
  return {'modules': modules, 'edges': edges, 'error': ''}
endfunction

function! s:FindCycle(modules, edges) abort
  let adjacency = {}
  for module in a:modules
    let adjacency[module] = []
  endfor
  for edge in a:edges
    call add(adjacency[edge.source], edge.target)
  endfor
  for module in a:modules
    call sort(adjacency[module])
  endfor

  let state = {}
  let stack = []
  for start in a:modules
    if get(state, start, 0) != 0
      continue
    endif
    let frames = [{'node': start, 'index': 0}]
    let state[start] = 1
    call add(stack, start)
    while !empty(frames)
      let top = frames[-1]
      if top.index >= len(adjacency[top.node])
        let state[top.node] = 2
        call remove(frames, -1)
        call remove(stack, -1)
        continue
      endif
      let target = adjacency[top.node][top.index]
      let top.index += 1
      if get(state, target, 0) == 0
        let state[target] = 1
        call add(stack, target)
        call add(frames, {'node': target, 'index': 0})
      elseif state[target] == 1
        let cycle = []
        let found = 0
        for node in stack
          if node ==# target
            let found = 1
          endif
          if found
            call add(cycle, node)
          endif
        endfor
        call add(cycle, target)
        return cycle
      endif
    endwhile
  endfor
  return []
endfunction

function! s:ValidateGraph(modules, edges) abort
  let cycle = s:FindCycle(a:modules, a:edges)
  if !empty(cycle)
    return 'Oberon architect: import cycle: ' . join(cycle, ' --> ')
  endif
  return ''
endfunction

function! s:PathExists(file) abort
  return !empty(getftype(a:file))
endfunction

function! s:ExistingModule(module) abort
  for extension in s:extensions
    let file = getcwd() . '/' . a:module . extension
    if s:PathExists(file)
      return file
    endif
  endfor
  return ''
endfunction

function! s:ModuleScaffold(name, dependencies) abort
  let lines = ['MODULE ' . a:name . ';']
  if !empty(a:dependencies)
    call add(lines, '')
    call add(lines, 'IMPORT ' . join(sort(copy(a:dependencies)), ', ') . ';')
  endif
  call add(lines, '')
  call add(lines, 'BEGIN')
  call add(lines, 'END ' . a:name . '.')
  return lines
endfunction

function! s:CreateExclusive(file, lines) abort
  if s:PathExists(a:file)
    return 1
  endif
  if !has('unix')
    return writefile(a:lines, a:file) == 0 ? 2 : 0
  endif
  let temporary = fnamemodify(a:file, ':h') . '/.'
        \ . fnamemodify(a:file, ':t') . '.' . getpid() . '.tmp'
  try
    if writefile(a:lines, temporary) != 0
      return 0
    endif
    call system('ln ' . shellescape(temporary) . ' '
          \ . shellescape(a:file) . ' 2>/dev/null')
    if v:shell_error == 0
      return 2
    endif
    if s:PathExists(a:file)
      return 1
    endif
    return 0
  finally
    if s:PathExists(temporary)
      call delete(temporary)
    endif
  endtry
endfunction

function! s:CreateModules(modules, edges) abort
  let dependencies = {}
  for module in a:modules
    let dependencies[module] = []
  endfor
  for edge in a:edges
    call add(dependencies[edge.source], edge.target)
  endfor

  let created = []
  let skipped = []
  let failed = []
  for module in sort(copy(a:modules))
    if !empty(s:ExistingModule(module))
      call add(skipped, module)
      continue
    endif
    let file = getcwd() . '/' . module . '.mod'
    let result = s:CreateExclusive(file, s:ModuleScaffold(module, dependencies[module]))
    if result == 2
      call add(created, module)
    elseif result == 1
      call add(skipped, module)
    else
      call add(failed, module)
    endif
  endfor
  return {'created': created, 'skipped': skipped, 'failed': failed}
endfunction

function! oberon#architect#Confirm() abort
  if exists('g:oberon_test_confirm')
    let value = g:oberon_test_confirm
    if type(value) == v:t_string
      if index(['yes', 'no', 'edit'], value) >= 0
        return value
      endif
    endif
    return value ? 'yes' : 'no'
  endif
  let choice = confirm('Implement modules?', "&Yes\n&No\n&Edit", 1)
  if choice == 1
    return 'yes'
  elseif choice == 3
    return 'edit'
  endif
  return 'no'
endfunction

function! oberon#architect#PreviewAddConnection() abort
  call oberon#graph#PreviewAddConnection()
endfunction

function! oberon#architect#PreviewDeleteConnection() abort
  call oberon#graph#PreviewDeleteConnection()
endfunction

function! oberon#architect#ApplyPreview(winid, confirmed) abort
  let relation = getwinvar(a:winid, 'oberon_preview_model', {})
  let sourcewin = get(relation, 'sourcewin', win_getid())
  call oberon#graph#ClosePreview(a:winid)
  if sourcewin != 0 && win_id2tabwin(sourcewin)[0] > 0
    call win_gotoid(sourcewin)
  endif
  if !a:confirmed
    return
  endif
  let lines = getline(1, '$')
  if !empty(get(relation, 'pre_source', []))
    let current = getline(1, '$')
    let range = get(relation, 'range', [0, 0])
    if range[0] > 0
      let before = len(relation.pre_source) >= range[0] - 1
            \ ? relation.pre_source[0 : range[0] - 2] : []
      let after = range[1] < len(relation.pre_source)
            \ ? relation.pre_source[range[1] :] : []
      let current = before + current + after
    endif
    let lines = current
  endif
  let updated = oberon#architect#ParseLines(lines)
  if !empty(get(updated, 'error', ''))
    echo updated.error
    return
  endif
  let result = s:CreateModules(updated.modules, updated.edges)
  call oberon#setup#Refresh()
  let message = 'Oberon architect: created ' . len(result.created)
        \ . ', skipped ' . len(result.skipped)
        \ . ', failed ' . len(result.failed)
  if !empty(result.failed)
    let message .= ' (' . join(result.failed, ', ') . ')'
  endif
  echo message
endfunction

function! oberon#architect#NotifyChange(bufnr) abort
  let wins = win_findbuf(a:bufnr)
  let winid = empty(wins) ? 0 : wins[0]
  call oberon#graph#PreviewChanged(winid)
endfunction

function! s:RunPreview(sketch, sourcewin, source_buf, range_start, range_end) abort
  let previewwin = oberon#graph#PreviewArchitecture(
        \ a:sketch.modules, a:sketch.edges)
  let relation = {
        \ 'spec': deepcopy(a:sketch), 'buffer': a:source_buf,
        \ 'sourcewin': a:sourcewin, 'range': [a:range_start, a:range_end]}
  let relation.pre_source = getbufline(a:source_buf, 1, '$')
  call setwinvar(previewwin, 'oberon_preview_model', relation)
  call win_gotoid(previewwin)
  redraw
  let choice = oberon#architect#Confirm()
  if choice !=# 'edit'
    call win_gotoid(a:sourcewin)
    call oberon#graph#ClosePreview(previewwin)
  elseif a:sourcewin != 0 && win_id2tabwin(a:sourcewin)[0] > 0
    call win_gotoid(a:sourcewin)
  endif
  return choice
endfunction

function! oberon#architect#Run(line1, line2, range) abort
  let lines = a:range ? getline(a:line1, a:line2) : getline(1, '$')
  let start_line = a:range ? a:line1 : 1
  let sketch = s:ParseSketch(lines, start_line)
  if !empty(sketch.error)
    echo sketch.error
    return
  endif
  let error = s:ValidateGraph(sketch.modules, sketch.edges)
  if !empty(error)
    echo error
    return
  endif

  let sourcewin = win_getid()
  let choice = s:RunPreview(sketch, sourcewin, bufnr('%'),
        \ a:range ? a:line1 : 0, a:range ? a:line2 : 0)
  if choice !=# 'yes'
    return
  endif
  let updated = oberon#architect#ParseLines(getline(1, '$'))
  if !empty(get(updated, 'error', ''))
    echo updated.error
    return
  endif
  let sketch = updated

  let result = s:CreateModules(sketch.modules, sketch.edges)
  call oberon#setup#Refresh()
  let message = 'Oberon architect: created ' . len(result.created)
        \ . ', skipped ' . len(result.skipped)
        \ . ', failed ' . len(result.failed)
  if !empty(result.failed)
    let message .= ' (' . join(result.failed, ', ') . ')'
  endif
  echo message
endfunction
