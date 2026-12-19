" Module discovery and metadata cache.

let s:extensions = ['.obn', '.Mod', '.mod', '.ob2']
let s:cache = {}

function! s:Roots() abort
  let roots = [getcwd()]
  for info in getbufinfo({'bufloaded': 1})
    if getbufvar(info.bufnr, '&filetype') ==# 'oberon' && !empty(info.name)
      let directory = simplify(fnamemodify(info.name, ':h'))
      if directory !~# '[/\\]$'
        let directory .= '/'
      endif
      call add(roots, directory)
    endif
  endfor
  let import_path = $OBNC_IMPORT_PATH
  if !empty(import_path)
    let separator = has('win32') ? ';' : ':'
    call extend(roots, split(import_path, separator))
  endif

  let seen = {}
  let unique = []
  for root in roots
    if empty(root)
      continue
    endif
    let root = simplify(fnamemodify(root, ':p'))
    if root !~# '[/\\]$'
      let root .= '/'
    endif
    if !has_key(seen, root)
      let seen[root] = 1
      call add(unique, root)
    endif
  endfor
  return unique
endfunction

function! s:CandidateFiles(root, module) abort
  let candidates = []
  for directory in [a:root, s:LibraryDirectory(a:root, a:module)]
    if empty(directory)
      continue
    endif
    for extension in s:extensions
      call add(candidates, directory . a:module . extension)
    endfor
  endfor
  return candidates
endfunction

function! s:LibraryDirectory(root, module) abort
  if !isdirectory(a:root)
    return ''
  endif
  let directories = readdir(a:root)
  for directory in sort(directories)
    if directory !~# '\m^[a-z][a-z0-9_]*$'
      continue
    endif
    let full = a:root . directory
    if !isdirectory(full)
      continue
    endif
    let prefix = '^' . escape(directory, '.*[]~^$') . '[A-Z]'
    if a:module =~# prefix
      return full . '/'
    endif
  endfor
  return ''
endfunction

function! s:FindModule(module) abort
  for root in s:Roots()
    for file in s:CandidateFiles(root, a:module)
      if filereadable(file)
        return simplify(fnamemodify(file, ':p'))
      endif
    endfor
  endfor
  return ''
endfunction

function! s:ModuleNamesIn(root) abort
  let names = {}
  if !isdirectory(a:root)
    return []
  endif
  for file in readdir(a:root)
    if file =~# '\m^[A-Za-z][A-Za-z0-9_]*\.\%(obn\|Mod\|mod\|ob2\)$'
      let names[fnamemodify(file, ':r')] = 1
    endif
  endfor
  return keys(names)
endfunction

function! s:AllModules() abort
  let names = {}
  for root in s:Roots()
    if !isdirectory(root)
      continue
    endif
    for name in s:ModuleNamesIn(root)
      let names[name] = 1
    endfor
    for directory in readdir(root)
      if directory !~# '\m^[a-z][a-z0-9_]*$'
        continue
      endif
      let full = root . directory
      if !isdirectory(full)
        continue
      endif
      for name in s:ModuleNamesIn(full . '/')
        if name =~# '^' . escape(directory, '.*[]~^$') . '[A-Z]'
          let names[name] = 1
        endif
      endfor
    endfor
  endfor
  return sort(keys(names))
endfunction

function! s:BufferFor(file) abort
  let full = simplify(fnamemodify(a:file, ':p'))
  for info in getbufinfo({'bufloaded': 1})
    if !empty(info.name) && simplify(fnamemodify(info.name, ':p')) ==# full
      return info.bufnr
    endif
  endfor
  return -1
endfunction

function! s:IndexFile(file) abort
  let full = simplify(fnamemodify(a:file, ':p'))
  let bufnr = s:BufferFor(full)
  if bufnr >= 0
    let tick = getbufvar(bufnr, 'changedtick')
    let cached = get(s:cache, full, {})
    if get(cached, 'tick', -1) == tick
      return cached.data
    endif
    let lines = getbufline(bufnr, 1, '$')
  else
    let mtime = getftime(full)
    let size = getfsize(full)
    let cached = get(s:cache, full, {})
    if get(cached, 'mtime', -2) == mtime && get(cached, 'size', -2) == size
      return cached.data
    endif
    let lines = filereadable(full) ? readfile(full) : []
  endif

  let data = oberon#parser#Parse(lines)
  let data.file = full
  let data.bufnr = bufnr
  if bufnr >= 0
    let s:cache[full] = {'tick': getbufvar(bufnr, 'changedtick'), 'data': data}
  else
    let s:cache[full] = {'mtime': getftime(full), 'size': getfsize(full), 'data': data}
  endif
  return data
endfunction

function! oberon#index#BufferData(bufnr) abort
  let cached = get(s:cache, 'buffer:' . a:bufnr, {})
  let tick = getbufvar(a:bufnr, 'changedtick')
  if get(cached, 'tick', -1) == tick
    return cached.data
  endif
  let data = oberon#parser#Parse(getbufline(a:bufnr, 1, '$'))
  let data.bufnr = a:bufnr
  let data.file = simplify(fnamemodify(bufname(a:bufnr), ':p'))
  let s:cache['buffer:' . a:bufnr] = {'tick': tick, 'data': data}
  return data
endfunction

function! oberon#index#Clear() abort
  let s:cache = {}
endfunction

function! oberon#index#FindModule(module) abort
  return s:FindModule(a:module)
endfunction

function! oberon#index#ModuleData(module) abort
  let file = s:FindModule(a:module)
  return empty(file) ? {} : s:IndexFile(file)
endfunction

function! oberon#index#ModuleNames() abort
  return s:AllModules()
endfunction

function! oberon#index#ModuleForBuffer(bufnr) abort
  let file = simplify(fnamemodify(bufname(a:bufnr), ':p'))
  let data = s:IndexFile(file)
  if !empty(data.module)
    return data.module
  endif
  return fnamemodify(file, ':r')
endfunction

function! oberon#index#ImportedModule(bufnr, qualifier) abort
  let data = oberon#index#BufferData(a:bufnr)
  for import in data.imports
    if import.name ==# a:qualifier
      return import.module
    endif
  endfor
  return ''
endfunction

function! oberon#index#ResolveQualifier(bufnr, qualifier) abort
  return oberon#index#ImportedModule(a:bufnr, a:qualifier)
endfunction

function! oberon#index#Exports(bufnr, qualifier) abort
  let module = oberon#index#ResolveQualifier(a:bufnr, a:qualifier)
  let data = oberon#index#ModuleData(module)
  if empty(data)
    return []
  endif
  return filter(copy(data.declarations), 'v:val.exported')
endfunction
