" Architecture sketch parsing and module scaffolding.

let s:sketch_pattern = '\m^\s*\([A-Za-z][A-Za-z0-9_]*\)\s*\%(-->\|──>\|->\)\s*\([A-Za-z][A-Za-z0-9_]*\)\s*$'
let s:extensions = ['.obn', '.Mod', '.mod', '.ob2']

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
    return g:oberon_test_confirm
  endif
  return confirm('Implement modules?', "&Yes\n&No", 2) == 1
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
  let previewwin = oberon#graph#PreviewArchitecture(sketch.modules, sketch.edges)
  let confirmed = 0
  try
    redraw
    let confirmed = oberon#architect#Confirm()
  finally
    call oberon#graph#ClosePreview(previewwin)
    if win_id2win(sourcewin) > 0
      call win_gotoid(sourcewin)
    endif
  endtry
  if !confirmed
    return
  endif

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
