" Module dependency graph for Oberon projects.

let s:buffer_name = '[Oberon Graph]'
let s:max_label_width = 36

function! s:GraphWindow() abort
  for info in getwininfo()
    if getbufvar(info.bufnr, 'oberon_graph', 0) &&
          \ !getbufvar(info.bufnr, 'oberon_graph_preview', 0)
      return info.winid
    endif
  endfor
  return 0
endfunction

function! s:WindowFor(winid) abort
  for info in getwininfo()
    if info.winid == a:winid
      return a:winid
    endif
  endfor
  return 0
endfunction

function! s:FindSourceWindow(graphwin) abort
  for info in getwininfo()
    if info.tabnr == tabpagenr() && info.winid != a:graphwin &&
          \ !getbufvar(info.bufnr, 'oberon_graph', 0)
      return info.winid
    endif
  endfor
  return 0
endfunction

function! s:ConfigureBuffer() abort
  setlocal buftype=nofile
  setlocal bufhidden=hide
  setlocal noswapfile
  setlocal nobuflisted
  setlocal nowrap
  setlocal cursorline
  setlocal foldmethod=manual
  setlocal nofoldenable
  let b:oberon_graph = 1
  nnoremap <buffer> <silent> <CR> :call oberon#graph#Activate()<CR>
  nnoremap <buffer> <silent> <2-LeftMouse> :call oberon#graph#Activate()<CR>
  nnoremap <buffer> <silent> <BS> :call oberon#graph#Back()<CR>
  nnoremap <buffer> <silent> q :call oberon#graph#Close()<CR>
endfunction

function! s:ConfigurePreviewBuffer() abort
  setlocal buftype=nofile
  setlocal bufhidden=wipe
  setlocal noswapfile
  setlocal nobuflisted
  setlocal nowrap
  setlocal cursorline
  setlocal foldmethod=manual
  setlocal nofoldenable
  let b:oberon_graph = 1
  let b:oberon_graph_preview = 1
  nnoremap <buffer> <silent> q :call oberon#graph#Close()<CR>
endfunction

function! s:EnsureGraphWindow() abort
  let winid = s:GraphWindow()
  if winid != 0
    call win_gotoid(winid)
    return winid
  endif
  execute 'botright 18split ' . fnameescape(s:buffer_name)
  call s:ConfigureBuffer()
  return win_getid()
endfunction

function! s:OpenPreviewWindow() abort
  let current = win_getid()
  let height = max([5, min([18, &lines - 5])])
  execute 'botright ' . height . 'new'
  call s:ConfigurePreviewBuffer()
  let previewwin = win_getid()
  call win_gotoid(current)
  return previewwin
endfunction

function! s:ClosePreviewWindow(winid) abort
  if a:winid == 0 || !s:WindowFor(a:winid)
    return
  endif
  let current = win_getid()
  if current == a:winid
    let source = s:FindSourceWindow(a:winid)
    if source != 0
      call win_gotoid(source)
    endif
  endif
  let win_number = win_id2win(a:winid)
  if win_number > 0
    execute win_number . 'close!'
  endif
  if current != a:winid && win_id2win(current) > 0
    call win_gotoid(current)
  endif
endfunction

function! s:ArchitectureModel(spec) abort
  let modules = sort(copy(a:spec.modules))
  let internal_edges = []
  let external_edges = []
  let external_names = {}
  let self_loops = {}
  let module_set = {}
  for module in modules
    let module_set[module] = 1
  endfor
  for edge in a:spec.edges
    let edge_data = {'from': edge.source, 'to': edge.target}
    if has_key(module_set, edge.target)
      call add(internal_edges, extend(copy(edge_data), {'external': 0}))
      if edge.source ==# edge.target
        let self_loops[edge.source] = 1
      endif
    else
      let external_names[edge.target] = 1
      call add(external_edges, extend(copy(edge_data), {'external': 1}))
    endif
  endfor
  return s:BuildGraph(modules, internal_edges, external_edges,
        \ external_names, self_loops)
endfunction

function! s:RenderArchitecture(spec, winid) abort
  let model = s:ArchitectureModel(a:spec)
  let blocks = []
  for comp_id in sort(keys(model.comps))
    if model.comps[comp_id].kind !=# 'external'
      let block = s:MakeBlock(model.comps[comp_id])
      let block.level = model.comps[comp_id].level
      call add(blocks, block)
    endif
  endfor
  call s:RenderBlocks('Architecture', blocks, model, 'root', a:winid,
        \ 'Oberon Architect')
endfunction

function! oberon#graph#PreviewArchitecture(modules, edges) abort
  let previewwin = s:OpenPreviewWindow()
  call s:RenderArchitecture({'modules': copy(a:modules), 'edges': copy(a:edges)},
        \ previewwin)
  if win_id2win(previewwin) > 0
    call win_gotoid(previewwin)
    call cursor(1, 1)
  endif
  return previewwin
endfunction

function! oberon#graph#ClosePreview(winid) abort
  call s:ClosePreviewWindow(a:winid)
endfunction

function! s:AddLine(lines, items, text, item) abort
  call add(a:lines, a:text)
  if !empty(a:item)
    let a:item.line = len(a:lines)
    if !has_key(a:item, 'key')
      let a:item.key = ''
    endif
    call add(a:items, a:item)
  endif
endfunction

function! s:ListIndex(list, value) abort
  let index = 0
  for item in a:list
    if item ==# a:value
      return index
    endif
    let index += 1
  endfor
  return -1
endfunction

function! s:Reverse(list) abort
  let result = []
  let index = len(a:list) - 1
  while index >= 0
    call add(result, a:list[index])
    let index -= 1
  endwhile
  return result
endfunction

function! s:Sccs(modules, adjacency) abort
  let reverse = {}
  for module in a:modules
    let reverse[module] = []
  endfor
  for module in a:modules
    for target in get(a:adjacency, module, [])
      call add(reverse[target], module)
    endfor
  endfor
  for module in a:modules
    call sort(a:adjacency[module])
    call sort(reverse[module])
  endfor

  let visited = {}
  let order = []
  for start in a:modules
    if has_key(visited, start)
      continue
    endif
    let visited[start] = 1
    let stack = [{'node': start, 'index': 0}]
    while !empty(stack)
      let top = stack[-1]
      let neighbors = a:adjacency[top.node]
      if top.index < len(neighbors)
        let neighbor = neighbors[top.index]
        let top.index += 1
        if !has_key(visited, neighbor)
          let visited[neighbor] = 1
          call add(stack, {'node': neighbor, 'index': 0})
        endif
      else
        call add(order, top.node)
        call remove(stack, -1)
      endif
    endwhile
  endfor

  let visited = {}
  let components = []
  for start in s:Reverse(order)
    if has_key(visited, start)
      continue
    endif
    let component = []
    let visited[start] = 1
    let stack = [start]
    while !empty(stack)
      let node = remove(stack, -1)
      call add(component, node)
      for neighbor in reverse[node]
        if !has_key(visited, neighbor)
          let visited[neighbor] = 1
          call add(stack, neighbor)
        endif
      endfor
    endwhile
    call sort(component)
    call add(components, component)
  endfor

  call sort(components, function('s:CompareModuleLists'))
  return components
endfunction

function! s:CompareModuleLists(left, right) abort
  if a:left[0] ==# a:right[0]
    return 0
  endif
  return a:left[0] <# a:right[0] ? -1 : 1
endfunction

function! s:CycleLabel(modules) abort
  if len(a:modules) <= 3
    return 'Cycle {' . join(a:modules, ', ') . '}'
  endif
  return 'Cycle {' . join(a:modules[0:2], ', ') . ', +' . (len(a:modules) - 3) . '}'
endfunction

function! s:BuildGraph(modules, internal_edges, external_edges, external_names, self_loops) abort
  let modules = copy(a:modules)
  let module_set = {}
  for module in modules
    let module_set[module] = 1
  endfor

  let adjacency = {}
  for module in modules
    let adjacency[module] = []
  endfor
  for edge in a:internal_edges
    call add(adjacency[edge.from], edge.to)
  endfor

  let module_comp = {}
  let comps = {}
  let sccs = s:Sccs(modules, adjacency)
  for scc in sccs
    let is_cycle = len(scc) > 1 || has_key(a:self_loops, scc[0])
    let comp_id = is_cycle ? 'cycle:' . join(scc, ',') : 'module:' . scc[0]
    let comp = {
          \ 'id': comp_id, 'kind': is_cycle ? 'cycle' : 'module',
          \ 'modules': copy(scc), 'label': is_cycle ? s:CycleLabel(scc) : scc[0],
          \ 'level': 0, 'page_key': ''}
    let comps[comp_id] = comp
    for module in scc
      let module_comp[module] = comp_id
    endfor
  endfor

  let comp_out = {}
  let comp_in = {}
  for comp_id in keys(comps)
    let comp_out[comp_id] = []
    let comp_in[comp_id] = []
  endfor
  for edge in a:internal_edges
    let from = module_comp[edge.from]
    let to = module_comp[edge.to]
    if from !=# to
      call s:AddCompEdge(comp_out, comp_in, from, to)
    endif
  endfor

  let external_ids = []
  for name in sort(keys(a:external_names))
    let comp_id = 'external:' . name
    let comps[comp_id] = {
          \ 'id': comp_id, 'kind': 'external', 'modules': [],
          \ 'label': '<' . name . '>', 'level': 0, 'page_key': 'external'}
    let comp_out[comp_id] = []
    let comp_in[comp_id] = []
    call add(external_ids, comp_id)
  endfor
  for edge in a:external_edges
    let from = module_comp[edge.from]
    let to = 'external:' . edge.to
    call s:AddCompEdge(comp_out, comp_in, from, to)
  endfor

  call s:CalculateLevels(comps, comp_out, comp_in)

  let all_edges = []
  for edge in a:internal_edges
    call add(all_edges, {
          \ 'from_module': edge.from, 'to_module': edge.to,
          \ 'from_comp': module_comp[edge.from], 'to_comp': module_comp[edge.to],
          \ 'external': 0})
  endfor
  for edge in a:external_edges
    call add(all_edges, {
          \ 'from_module': edge.from, 'to_module': edge.to,
          \ 'from_comp': module_comp[edge.from], 'to_comp': 'external:' . edge.to,
          \ 'external': 1})
  endfor

  let pages = s:BuildPages(modules, comps, comp_out, comp_in, external_ids)
  for page in pages
    for comp_id in page.comps
      let comps[comp_id].page_key = page.key
    endfor
  endfor

  return {
        \ 'modules': modules, 'module_set': module_set, 'module_comp': module_comp,
        \ 'comps': comps, 'comp_out': comp_out, 'comp_in': comp_in,
        \ 'edges': all_edges, 'pages': pages, 'self_loops': a:self_loops}
endfunction

function! s:BuildModel() abort
  let modules = oberon#index#ModuleNames()
  let module_set = {}
  for module in modules
    let module_set[module] = 1
  endfor
  let internal_edges = []
  let external_edges = []
  let external_names = {}
  let self_loops = {}
  let seen_edges = {}
  for module in modules
    let data = oberon#index#ModuleData(module)
    for import in get(data, 'imports', [])
      let target = import.module
      if empty(target)
        continue
      endif
      let edge_key = module . "\t" . target
      if has_key(seen_edges, edge_key)
        continue
      endif
      let seen_edges[edge_key] = 1
      if has_key(module_set, target)
        call add(internal_edges, {'from': module, 'to': target, 'external': 0})
        if module ==# target
          let self_loops[module] = 1
        endif
      else
        let external_names[target] = 1
        call add(external_edges, {'from': module, 'to': target, 'external': 1})
      endif
    endfor
  endfor

  return s:BuildGraph(modules, internal_edges, external_edges,
        \ external_names, self_loops)
endfunction

function! s:AddCompEdge(comp_out, comp_in, from, to) abort
  if s:ListIndex(a:comp_out[a:from], a:to) < 0
    call add(a:comp_out[a:from], a:to)
  endif
  if s:ListIndex(a:comp_in[a:to], a:from) < 0
    call add(a:comp_in[a:to], a:from)
  endif
endfunction

function! s:CalculateLevels(comps, comp_out, comp_in) abort
  let remaining = {}
  let queue = []
  for comp_id in keys(a:comps)
    let internal_targets = 0
    for target in a:comp_out[comp_id]
      if a:comps[target].kind !=# 'external'
        let internal_targets += 1
      endif
    endfor
    let remaining[comp_id] = internal_targets
    if remaining[comp_id] == 0
      let a:comps[comp_id].level = 0
      if a:comps[comp_id].kind !=# 'external'
        call add(queue, comp_id)
      endif
    endif
  endfor
  call sort(queue)

  while !empty(queue)
    let current = remove(queue, 0)
    let next_level = a:comps[current].level + 1
    for predecessor in a:comp_in[current]
      if a:comps[predecessor].kind ==# 'external'
        continue
      endif
      if next_level > a:comps[predecessor].level
        let a:comps[predecessor].level = next_level
      endif
      let remaining[predecessor] -= 1
      if remaining[predecessor] == 0
        call add(queue, predecessor)
      endif
    endfor
  endwhile
endfunction

function! s:SortCompIds(comp_ids, comps) abort
  let list = copy(a:comp_ids)
  let wrapped = []
  for comp_id in list
    call add(wrapped, {'id': comp_id, 'label': a:comps[comp_id].label})
  endfor
  call sort(wrapped, function('s:CompareBlocksByLabel'))
  return map(wrapped, 'v:val.id')
endfunction

function! s:CompareBlocksByLabel(left, right) abort
  let left_label = tolower(a:left.label)
  let right_label = tolower(a:right.label)
  if left_label ==# right_label
    return 0
  endif
  return left_label <# right_label ? -1 : 1
endfunction

function! s:CompareOrderedBlocks(left, right) abort
  let by_label = s:CompareBlocksByLabel(a:left, a:right)
  if by_label != 0
    return by_label
  endif
  if a:left.id ==# a:right.id
    return 0
  endif
  return a:left.id <# a:right.id ? -1 : 1
endfunction

function! s:CompareBarycentric(left, right) abort
  let left_num = a:left.total * a:right.weight
  let right_num = a:right.total * a:left.weight
  if left_num != right_num
    return left_num < right_num ? -1 : 1
  endif
  if a:left.row != a:right.row
    return a:left.row - a:right.row
  endif
  let by_label = s:CompareBlocksByLabel(a:left.block, a:right.block)
  if by_label != 0
    return by_label
  endif
  return a:left.block.id <# a:right.block.id ? -1 : 1
endfunction

function! s:OrderColumn(column, ordered, source_col, neighbors) abort
  let source_pos = {}
  let index = 0
  for block in a:ordered[a:source_col].blocks
    let source_pos[block.id] = index
    let index += 1
  endfor
  let wrapped = []
  for block in a:column.blocks
    let total = 0
    let weight = 0
    let neighbor_list = get(a:neighbors, block.id, [])
    for neighbor in neighbor_list
      if has_key(source_pos, neighbor)
        let total += source_pos[neighbor]
        let weight += 1
      endif
    endfor
    if weight == 0
      let total = block.row
      let weight = 1
    endif
    call add(wrapped, {'block': block, 'total': total,
          \ 'weight': weight, 'row': block.row})
  endfor
  call sort(wrapped, function('s:CompareBarycentric'))
  let a:column.blocks = map(wrapped, 'v:val.block')
  let index = 0
  for block in a:column.blocks
    let block.row = index
    let index += 1
  endfor
endfunction

function! s:OptimizeRows(ordered, edges) abort
  if len(a:ordered) < 2
    return
  endif
  let neighbors = {}
  for column in a:ordered
    for block in column.blocks
      let neighbors[block.id] = []
    endfor
  endfor
  for edge in a:edges
    if s:ListIndex(neighbors[edge.from], edge.to) < 0
      call add(neighbors[edge.from], edge.to)
    endif
    if s:ListIndex(neighbors[edge.to], edge.from) < 0
      call add(neighbors[edge.to], edge.from)
    endif
  endfor
  for iteration in range(2)
    let col_index = 1
    while col_index < len(a:ordered)
      call s:OrderColumn(a:ordered[col_index], a:ordered,
            \ col_index - 1, neighbors)
      let col_index += 1
    endwhile
    let col_index = len(a:ordered) - 2
    while col_index >= 0
      call s:OrderColumn(a:ordered[col_index], a:ordered,
            \ col_index + 1, neighbors)
      let col_index -= 1
    endwhile
  endfor
endfunction

function! s:BuildPages(modules, comps, comp_out, comp_in, external_ids) abort
  let internal_ids = []
  for comp_id in keys(a:comps)
    if a:comps[comp_id].kind !=# 'external'
      call add(internal_ids, comp_id)
    endif
  endfor

  let undirected = {}
  for comp_id in internal_ids
    let undirected[comp_id] = []
  endfor
  for comp_id in internal_ids
    for target in a:comp_out[comp_id]
      if a:comps[target].kind ==# 'external'
        continue
      endif
      if s:ListIndex(undirected[comp_id], target) < 0
        call add(undirected[comp_id], target)
      endif
      if s:ListIndex(undirected[target], comp_id) < 0
        call add(undirected[target], comp_id)
      endif
    endfor
  endfor

  let seen = {}
  let pages = []
  for start in sort(internal_ids)
    if has_key(seen, start)
      continue
    endif
    let component_sets = []
    let seen[start] = 1
    let stack = [start]
    while !empty(stack)
      let current = remove(stack, -1)
      call add(component_sets, current)
      for neighbor in undirected[current]
        if !has_key(seen, neighbor)
          let seen[neighbor] = 1
          call add(stack, neighbor)
        endif
      endfor
    endwhile

    let min_module = ''
    let node_set = {}
    for comp_id in component_sets
      let node_set[comp_id] = 1
      for module in a:comps[comp_id].modules
        if empty(min_module) || module <# min_module
          let min_module = module
        endif
      endfor
    endfor
    let page_key = 'page:' . min_module
    let title = s:PageTitle(component_sets, node_set, a:comps, a:comp_in)
    call add(pages, {
          \ 'key': page_key, 'title': title, 'kind': 'page',
          \ 'comps': s:SortCompIds(component_sets, a:comps)})
  endfor

  if !empty(a:external_ids)
    call add(pages, {
          \ 'key': 'external', 'title': 'External', 'kind': 'external',
          \ 'comps': s:SortCompIds(a:external_ids, a:comps)})
  endif

  let wrapped = []
  for page in pages
    call add(wrapped, {'page': page, 'label': page.title})
  endfor
  call sort(wrapped, function('s:ComparePageWrappers'))
  return map(wrapped, 'v:val.page')
endfunction

function! s:ComparePageWrappers(left, right) abort
  let left_label = tolower(a:left.label)
  let right_label = tolower(a:right.label)
  if left_label ==# right_label
    return 0
  endif
  return left_label <# right_label ? -1 : 1
endfunction

function! s:PageTitle(component_sets, node_set, comps, comp_in) abort
  if len(a:component_sets) == 1
    return a:comps[a:component_sets[0]].label
  endif
  let sources = []
  for comp_id in a:component_sets
    let has_external_parent = 0
    for source in get(a:comp_in, comp_id, [])
      if has_key(a:node_set, source)
        let has_external_parent = 1
        break
      endif
    endfor
    if !has_external_parent
      call add(sources, a:comps[comp_id])
    endif
  endfor
  call sort(sources, function('s:CompareBlocksByLabel'))
  let base = empty(sources) ? a:comps[a:component_sets[0]] : sources[0]
  return base.label . ' +' . (len(a:component_sets) - 1)
endfunction

function! s:MaxBlocks() abort
  let value = str2nr(string(get(g:, 'oberon_graph_max_blocks', 20)))
  return value < 1 ? 1 : value
endfunction

function! s:UseUnicode() abort
  return !get(g:, 'oberon_graph_ascii', 0) && has('multi_byte') && &encoding =~? '^utf-\?8$'
endfunction

function! s:Chars() abort
  if s:UseUnicode()
    return {
          \ 'tl': '┌', 'tr': '┐', 'bl': '└', 'br': '┘',
          \ 'h': '─', 'v': '│', 'arrow': ' ──> '}
  endif
  return {
        \ 'tl': '+', 'tr': '+', 'bl': '+', 'br': '+',
        \ 'h': '-', 'v': '|', 'arrow': ' -> '}
endfunction

function! s:PadRight(text, width) abort
  let padding = a:width - strdisplaywidth(a:text)
  return a:text . repeat(' ', padding > 0 ? padding : 0)
endfunction

function! s:FitLabel(label, width) abort
  let label = substitute(a:label, '\r\|\n', ' ', 'g')
  if strdisplaywidth(label) <= a:width
    return label
  endif
  let result = ''
  let used = 0
  for char in split(label, '\zs')
    let char_width = strdisplaywidth(char)
    if used + char_width > a:width - 2
      break
    endif
    let result .= char
    let used += char_width
  endfor
  return result . '..'
endfunction

function! s:BoxLines(label, column_width, height, chars) abort
  let inner = a:column_width - 4
  let fitted = s:FitLabel(a:label, inner)
  let top = a:chars.tl . repeat(a:chars.h, a:column_width - 2) . a:chars.tr
  let middle = a:chars.v . ' ' . s:PadRight(fitted, inner) . ' ' . a:chars.v
  let bottom = a:chars.bl . repeat(a:chars.h, a:column_width - 2) . a:chars.br
  let lines = [top, middle]
  let blank = a:chars.v . repeat(' ', a:column_width - 2) . a:chars.v
  while len(lines) < a:height - 1
    call add(lines, blank)
  endwhile
  call add(lines, bottom)
  return lines
endfunction

function! s:NewDiagram(width, height) abort
  let cells = []
  let masks = []
  let owners = []
  let crossings = []
  for row_index in range(a:height)
    call add(cells, repeat([' '], a:width))
    call add(masks, repeat([0], a:width))
    call add(owners, repeat([''], a:width))
    call add(crossings, repeat([0], a:width))
  endfor
  return {'cells': cells, 'masks': masks,
        \ 'owners': owners, 'crossings': crossings}
endfunction

function! s:PutText(cells, row, col, text) abort
  let index = 0
  for char in split(a:text, '\zs')
    let x = a:col + index
    if x >= 0 && x < len(a:cells[a:row])
      let a:cells[a:row][x] = char
    endif
    let index += 1
  endfor
endfunction

function! s:TouchCell(masks, owners, crossings, y, x, dirs, owner) abort
  if a:y < 0 || a:y >= len(a:masks) ||
        \ a:x < 0 || a:x >= len(a:masks[a:y])
    return
  endif
  let current = a:masks[a:y][a:x]
  if current == 0
    let a:masks[a:y][a:x] = a:dirs
    let a:owners[a:y][a:x] = a:owner
    return
  endif
  let current_dirs = and(current, 15)
  let new_dirs = and(a:dirs, 15)
  if a:owners[a:y][a:x] !=# a:owner &&
        \ ((and(current_dirs, 12) != 0 && and(new_dirs, 3) != 0) ||
        \  (and(current_dirs, 3) != 0 && and(new_dirs, 12) != 0))
    let a:crossings[a:y][a:x] = 1
  endif
  let a:masks[a:y][a:x] = or(current, a:dirs)
endfunction

function! s:AddHorizontal(masks, owners, crossings, y, x1, x2, owner) abort
  let left = min([a:x1, a:x2])
  let right = max([a:x1, a:x2])
  if left == right
    return
  endif
  call s:TouchCell(a:masks, a:owners, a:crossings, a:y, left, 8, a:owner)
  let x = left + 1
  while x < right
    call s:TouchCell(a:masks, a:owners, a:crossings, a:y, x, 12, a:owner)
    let x += 1
  endwhile
  call s:TouchCell(a:masks, a:owners, a:crossings, a:y, right, 4, a:owner)
endfunction

function! s:AddVertical(masks, owners, crossings, x, y1, y2, owner) abort
  let top = min([a:y1, a:y2])
  let bottom = max([a:y1, a:y2])
  if top == bottom
    return
  endif
  call s:TouchCell(a:masks, a:owners, a:crossings, top, a:x, 2, a:owner)
  let y = top + 1
  while y < bottom
    call s:TouchCell(a:masks, a:owners, a:crossings, y, a:x, 3, a:owner)
    let y += 1
  endwhile
  call s:TouchCell(a:masks, a:owners, a:crossings, bottom, a:x, 1, a:owner)
endfunction

function! s:SetArrow(masks, owners, crossings, y, x, direction, owner) abort
  let bits = {'right': 16, 'left': 32, 'up': 64, 'down': 128}
  if a:masks[a:y][a:x] == 0
    let a:owners[a:y][a:x] = a:owner
  endif
  let a:masks[a:y][a:x] = or(a:masks[a:y][a:x], get(bits, a:direction, 0))
endfunction

function! s:MaskGlyph(mask, crossing, unicode) abort
  if a:crossing
    return a:unicode ? '╳' : 'x'
  endif
  if and(a:mask, 16)
    return '>'
  elseif and(a:mask, 32)
    return '<'
  elseif and(a:mask, 64)
    return '^'
  elseif and(a:mask, 128)
    return 'v'
  endif
  let dirs = and(a:mask, 15)
  if dirs == 0
    return ' '
  endif
  if !a:unicode
    if dirs == 1 || dirs == 2 || dirs == 3
      return '|'
    elseif dirs == 4 || dirs == 8 || dirs == 12
      return '-'
    endif
    return '+'
  endif
  let glyphs = {
        \ 1: '│', 2: '│', 3: '│',
        \ 4: '─', 8: '─', 12: '─',
        \ 9: '└', 5: '┘', 10: '┌', 6: '┐',
        \ 11: '├', 7: '┤', 13: '┴', 14: '┬',
        \ 15: '┼'}
  return get(glyphs, string(dirs), ' ')
endfunction

function! s:ByteColumn(row, display_col) abort
  if a:display_col <= 0
    return 1
  endif
  return strlen(join(a:row[0 : a:display_col - 1], '')) + 1
endfunction

function! s:RouteKey(route) abort
  return a:route.from.id . "\t" . a:route.to.id
endfunction

function! s:CompareRouteOrder(left, right) abort
  let left_key = s:RouteKey(a:left)
  let right_key = s:RouteKey(a:right)
  if left_key ==# right_key
    return 0
  endif
  return left_key <# right_key ? -1 : 1
endfunction

function! s:AssignPorts(routes, blocks) abort
  let row_blocks = {}
  for block in a:blocks
    let row_blocks[string(block.row)] = block
  endfor
  let endpoints = {}
  for row_key in keys(row_blocks)
    let endpoints[row_key] = []
  endfor
  for route in a:routes
    if route.direct
      let route.source_y = route.from.middle_y
      let route.target_y = route.to.middle_y
    else
      call add(endpoints[string(route.from.row)],
            \ {'route': route, 'kind': 'source'})
      call add(endpoints[string(route.to.row)],
            \ {'route': route, 'kind': 'target'})
    endif
  endfor
  for row_key in keys(endpoints)
    let block = row_blocks[row_key]
    let slots = range(block.top_y + 1, block.bottom_y - 1)
    call filter(slots, 'v:val != block.middle_y')
    let list = endpoints[row_key]
    call sort(list, {a, b ->
          \ s:RouteKey(a.route) ==# s:RouteKey(b.route)
          \ ? (a.kind ==# b.kind ? 0 : a.kind <# b.kind ? -1 : 1)
          \ : s:RouteKey(a.route) <# s:RouteKey(b.route) ? -1 : 1})
    let index = 0
    for endpoint in list
      let y = get(slots, index, block.bottom_y)
      if endpoint.kind ==# 'source'
        let endpoint.route.source_y = y
      else
        let endpoint.route.target_y = y
      endif
      let index += 1
    endfor
  endfor
endfunction

function! s:CompareLaneOrder(left, right) abort
  if a:left.role !=# a:right.role
    return a:left.role ==# 'e' ? -1 : 1
  endif
  if a:left.role ==# 'e'
    let left_row = -a:left.route.source_y
    let right_row = -a:right.route.source_y
  else
    let left_row = a:left.route.target_y
    let right_row = a:right.route.target_y
  endif
  if left_row != right_row
    return left_row - right_row
  endif
  return s:CompareRouteOrder(a:left.route, a:right.route)
endfunction

function! s:MakeBlock(comp) abort
  return {
        \ 'id': a:comp.id, 'kind': a:comp.kind, 'label': a:comp.label,
        \ 'level': a:comp.level, 'comps': [a:comp.id]}
endfunction

function! s:BlocksForComps(comp_ids, model) abort
  let blocks = []
  for comp_id in a:comp_ids
    if has_key(a:model.comps, comp_id)
      call add(blocks, s:MakeBlock(a:model.comps[comp_id]))
    endif
  endfor
  return blocks
endfunction



function! s:EdgesForBlocks(blocks, model) abort
  let comp_to_block = {}
  for block in a:blocks
    for comp_id in block.comps
      let comp_to_block[comp_id] = block
    endfor
  endfor

  let internal = {}
  let portals = {}
  for block in a:blocks
    for comp_id in block.comps
      for target in get(a:model.comp_out, comp_id, [])
        let target_block = get(comp_to_block, target, {})
        if !empty(target_block)
          if target_block.id !=# block.id
            let key = block.id . "\t" . target_block.id
            if !has_key(internal, key)
              let internal[key] = {
                    \ 'from': block.id, 'to': target_block.id,
                    \ 'from_label': block.label, 'to_label': target_block.label,
                    \ 'portal': 0}
            endif
          endif
        else
          let target_comp = a:model.comps[target]
          let key = block.id . "\t" . target
          if !has_key(portals, key)
            let portals[key] = {
                  \ 'from': block.id, 'from_label': block.label,
                  \ 'to_comp': target, 'to_label': target_comp.label,
                  \ 'target_page': target_comp.page_key, 'portal': 1}
          endif
        endif
      endfor
    endfor
  endfor

  let internal_list = values(internal)
  let portal_list = values(portals)
  call sort(internal_list, function('s:CompareEdgeLabels'))
  call sort(portal_list, function('s:CompareEdgeLabels'))
  return [internal_list, portal_list]
endfunction

function! s:CompareEdgeLabels(left, right) abort
  let left_key = tolower(a:left.from_label . "\t" . a:left.to_label)
  let right_key = tolower(a:right.from_label . "\t" . a:right.to_label)
  if left_key ==# right_key
    return 0
  endif
  return left_key <# right_key ? -1 : 1
endfunction

function! s:SummarizeByLevel(blocks, parent_key, model) abort
  let groups = {}
  for block in a:blocks
    let level = block.level
    if !has_key(groups, level)
      let groups[level] = []
    endif
    call add(groups[level], block)
  endfor

  let result = []
  for level in sort(map(keys(groups), 'str2nr(v:val)'), {a, b -> a - b})
    let members = groups[level]
    let comps = []
    for member in members
      call extend(comps, member.comps)
    endfor
    let group_id = a:parent_key . ':level:' . level
    let label = 'Level ' . level . ' (' . len(members) . ')'
    let block = {
          \ 'id': group_id, 'kind': 'group', 'label': label,
          \ 'level': level, 'comps': comps}
    call add(result, block)
    let b:oberon_graph_group_specs[group_id] = {
          \ 'comps': copy(comps), 'title': label, 'mode': 'level'}
  endfor
  return result
endfunction

function! s:CompareConsumerBlocks(left, right) abort
  if a:left.consumers ==# a:right.consumers
    return s:CompareBlocksByLabel(a:left, a:right)
  endif
  return a:left.consumers <# a:right.consumers ? -1 : 1
endfunction

function! s:SummarizeByConsumers(blocks, parent_key, model) abort
  let wrapped = []
  for block in a:blocks
    let consumers = []
    for comp_id in block.comps
      for source in get(a:model.comp_in, comp_id, [])
        let source_comp = a:model.comps[source]
        if source_comp.kind !=# 'external'
          call add(consumers, source_comp.label)
        endif
      endfor
    endfor
    call sort(consumers)
    call add(wrapped, {
          \ 'block': block, 'label': block.label,
          \ 'consumers': join(unique(consumers), ',')})
  endfor
  call sort(wrapped, function('s:CompareConsumerBlocks'))

  let max_blocks = s:MaxBlocks()
  let result = []
  let index = 0
  let chunk = 0
  while index < len(wrapped)
    let members = wrapped[index : index + max_blocks - 1]
    let comps = []
    for member in members
      call extend(comps, member.block.comps)
    endfor
    let chunk += 1
    let group_id = a:parent_key . ':chunk:' . chunk
    let label = 'Group ' . chunk . ' (' . len(members) . ')'
    call add(result, {
          \ 'id': group_id, 'kind': 'group', 'label': label,
          \ 'level': members[0].block.level, 'comps': comps})
    let b:oberon_graph_group_specs[group_id] = {
          \ 'comps': copy(comps), 'title': label, 'mode': 'chunk'}
    let index += max_blocks
  endwhile
  return result
endfunction

function! s:PageTitleForKey(model, page_key) abort
  if a:page_key ==# 'overview'
    return 'Overview'
  elseif a:page_key ==# 'external'
    return 'External'
  endif
  for page in a:model.pages
    if page.key ==# a:page_key
      return page.title
    endif
  endfor
  if exists('b:oberon_graph_pages') && has_key(b:oberon_graph_pages, a:page_key)
    return b:oberon_graph_pages[a:page_key].title
  endif
  return a:page_key
endfunction

function! s:AddConnectionLines(lines, items, internal, portals, model, chars) abort
  call s:AddLine(a:lines, a:items, '', {})
  call s:AddLine(a:lines, a:items, 'Connections:', {})
  if empty(a:internal) && empty(a:portals)
    call s:AddLine(a:lines, a:items, '  (none)', {})
    return
  endif
  for edge in a:internal
    call s:AddLine(a:lines, a:items,
          \ '  ' . edge.from_label . a:chars.arrow . edge.to_label, {})
  endfor
  for edge in a:portals
    let page_title = s:PageTitleForKey(a:model, edge.target_page)
    call s:AddLine(a:lines, a:items,
          \ '  ' . edge.from_label . a:chars.arrow . edge.to_label . '  [' . page_title . ']',
          \ {'kind': 'portal', 'key': 'portal:' . edge.from . ':' . edge.to_comp,
          \  'target_page': edge.target_page, 'target_comp': edge.to_comp})
  endfor
endfunction

function! s:BlocksWithLevels(blocks, model) abort
  let connections = s:ConnectedBlocks(a:blocks, a:model)
  let levels = s:AssignLevels(connections, a:blocks)
  let result = []
  for block in a:blocks
    let copy = copy(block)
    let copy.level = levels[block.id]
    call add(result, copy)
  endfor
  return result
endfunction

function! s:ConnectedBlocks(blocks, model) abort
  let comp_to_block = {}
  for block in a:blocks
    for comp_id in block.comps
      let comp_to_block[comp_id] = block.id
    endfor
  endfor
  let result = {}
  for block in a:blocks
    let result[block.id] = []
  endfor
  for block in a:blocks
    for comp_id in block.comps
      for target in get(a:model.comp_out, comp_id, [])
        let target_id = get(comp_to_block, target, '')
        if !empty(target_id) && target_id !=# block.id
          if s:ListIndex(result[block.id], target_id) < 0
            call add(result[block.id], target_id)
          endif
        endif
      endfor
    endfor
  endfor
  return result
endfunction

function! s:BlockLevel(block_id, adjacency, levels, visiting) abort
  if has_key(a:levels, a:block_id)
    return a:levels[a:block_id]
  endif
  if has_key(a:visiting, a:block_id)
    return 0
  endif
  let a:visiting[a:block_id] = 1
  let max_level = 0
  for target in get(a:adjacency, a:block_id, [])
    let candidate = s:BlockLevel(target, a:adjacency, a:levels, a:visiting) + 1
    if candidate > max_level
      let max_level = candidate
    endif
  endfor
  let a:levels[a:block_id] = max_level
  return max_level
endfunction

function! s:AssignLevels(adjacency, blocks) abort
  let levels = {}
  let visiting = {}
  for block in a:blocks
    call s:BlockLevel(block.id, a:adjacency, levels, visiting)
  endfor
  return levels
endfunction

function! s:RenderBlocks(title, blocks, model, mode, winid, header) abort
  let chars = s:Chars()
  let lines = []
  let items = []
  let blocks = s:BlocksWithLevels(a:blocks, a:model)
  call s:AddLine(lines, items, a:header . ': ' . a:title, {})
  if a:header ==# 'Oberon Graph'
    call s:AddLine(lines, items, 'Enter: open  Backspace: back', {})
  else
    call s:AddLine(lines, items, 'Preview only; no files changed', {})
  endif
  call s:AddLine(lines, items, '', {})
  if empty(blocks)
    call s:AddConnectionLines(lines, items, [], [], a:model, chars)
    call s:RenderBuffer(lines, items, a:winid)
    return
  endif

  let columns = {}
  for block in blocks
    if !has_key(columns, block.level)
      let columns[block.level] = []
    endif
    call add(columns[block.level], block)
  endfor
  let levels = reverse(sort(map(keys(columns), 'str2nr(v:val)')))
  let ordered = []
  let col_index = 0
  for level in levels
    let column_blocks = columns[level]
    call sort(column_blocks, function('s:CompareOrderedBlocks'))
    let row_index = 0
    for block in column_blocks
      let block.col = col_index
      let block.row = row_index
      let row_index += 1
    endfor
    call add(ordered, {'level': level, 'blocks': column_blocks})
    let col_index += 1
  endfor

  let [internal, portals] = s:EdgesForBlocks(blocks, a:model)
  let block_by_id = {}
  for block in blocks
    let block_by_id[block.id] = block
  endfor
  call s:OptimizeRows(ordered, internal)

  let widths = []
  for column in ordered
    let widest = 0
    for block in column.blocks
      let w = strdisplaywidth(s:FitLabel(block.label, s:max_label_width))
      if w > widest
        let widest = w
      endif
    endfor
    call add(widths, widest + 4)
  endfor
  let max_rows = 0
  for column in ordered
    if len(column.blocks) > max_rows
      let max_rows = len(column.blocks)
    endif
  endfor

  let row_endpoints = {}
  for row_index in range(max_rows)
    let row_endpoints[row_index] = 0
  endfor
  for edge in internal
    let from = block_by_id[edge.from]
    let to = block_by_id[edge.to]
    if to.col != from.col + 1 || to.row != from.row
      let row_endpoints[from.row] += 1
      let row_endpoints[to.row] += 1
    endif
  endfor
  let row_heights = {}
  for row_index in range(max_rows)
    let needed = 3
    let candidate = row_endpoints[row_index] + 3
    if candidate > needed
      let needed = candidate
    endif
    let row_heights[string(row_index)] = needed
  endfor

  let routes = []
  for edge in internal
    let from = block_by_id[edge.from]
    let to = block_by_id[edge.to]
    let route = {
          \ 'edge': edge, 'from': from, 'to': to,
          \ 'source_gap': from.col + 1, 'target_gap': to.col,
          \ 'source_y': 0, 'target_y': 0, 'trunk_y': 0}
    let route.direct = to.col == from.col + 1 && to.row == from.row ? 1 : 0
    call add(routes, route)
  endfor
  call sort(routes, function('s:CompareRouteOrder'))

  let gap_count = len(ordered) + 1
  let lanes = {}
  for gap_index in range(gap_count)
    let lanes[gap_index] = []
  endfor
  for route in routes
    if route.direct
      continue
    endif
    let exit_lane = {'route': route, 'role': 'e', 'x': 0}
    let route.exit_lane = exit_lane
    call add(lanes[route.source_gap], exit_lane)
    if route.target_gap != route.source_gap
      let entry_lane = {'route': route, 'role': 'i', 'x': 0}
      let route.entry_lane = entry_lane
      call add(lanes[route.target_gap], entry_lane)
    else
      let route.entry_lane = exit_lane
    endif
  endfor
  for gap_index in range(gap_count)
    call sort(lanes[gap_index], function('s:CompareLaneOrder'))
  endfor

  let gap_widths = []
  let gap_x = []
  let col_x = []
  let cursor = 0
  for gap_index in range(gap_count)
    let width = max([2, len(lanes[gap_index]) + 2])
    call add(gap_widths, width)
    call add(gap_x, cursor)
    let cursor += width
    if gap_index < len(ordered)
      call add(col_x, cursor)
      let cursor += widths[gap_index]
    endif
  endfor
  let total_width = cursor
  for gap_index in range(gap_count)
    let lane_index = 0
    for lane in lanes[gap_index]
      let lane.x = gap_x[gap_index] + 1 + lane_index
      let lane_index += 1
    endfor
  endfor

  let row_y = 1
  for row_index in range(max_rows)
    let height = row_heights[string(row_index)]
    for col_index in range(len(ordered))
      if row_index < len(ordered[col_index].blocks)
        let block = ordered[col_index].blocks[row_index]
        let block.x = col_x[col_index]
        let block.width = widths[col_index]
        let block.height = height
        let block.top_y = row_y
        let block.middle_y = row_y + 1
        let block.bottom_y = row_y + height - 1
      endif
    endfor
    let row_y += height + 1
  endfor

  call s:AssignPorts(routes, blocks)

  let bottom = 0
  for block in blocks
    if block.bottom_y > bottom
      let bottom = block.bottom_y
    endif
  endfor
  let trunk_y = bottom + 1
  for route in routes
    if route.direct || route.target_gap == route.source_gap
      continue
    endif
    let route.trunk_y = trunk_y
    let trunk_y += 1
  endfor

  let canvas_height = max([bottom, trunk_y - 1]) + 2
  let diagram = s:NewDiagram(total_width, canvas_height)
  let cells = diagram.cells
  let masks = diagram.masks
  let owners = diagram.owners
  let crossings = diagram.crossings
  for col_index in range(len(ordered))
    let header = s:PadRight('Level ' . ordered[col_index].level, widths[col_index])
    call s:PutText(cells, 0, col_x[col_index], header)
  endfor
  for block in blocks
    let box = s:BoxLines(block.label, block.width, block.height, chars)
    for line_offset in range(len(box))
      call s:PutText(cells, block.top_y + line_offset, block.x, box[line_offset])
    endfor
  endfor

  for route in routes
    let owner = s:RouteKey(route)
    if route.direct
      let gap = route.source_gap
      let end_x = gap_x[gap] + gap_widths[gap] - 1
      call s:AddHorizontal(masks, owners, crossings,
            \ route.source_y, gap_x[gap], end_x, owner)
      call s:SetArrow(masks, owners, crossings,
            \ route.source_y, end_x, 'right', owner)
    elseif route.target_gap == route.source_gap
      let gap = route.source_gap
      let lane_x = route.exit_lane.x
      let end_x = gap_x[gap] + gap_widths[gap] - 1
      call s:AddHorizontal(masks, owners, crossings,
            \ route.source_y, gap_x[gap], lane_x, owner)
      call s:AddVertical(masks, owners, crossings,
            \ lane_x, route.source_y, route.target_y, owner)
      call s:AddHorizontal(masks, owners, crossings,
            \ route.target_y, lane_x, end_x, owner)
      call s:SetArrow(masks, owners, crossings,
            \ route.target_y, end_x, 'right', owner)
    else
      let exit_x = route.exit_lane.x
      let entry_x = route.entry_lane.x
      let end_x = gap_x[route.target_gap] + gap_widths[route.target_gap] - 1
      call s:AddHorizontal(masks, owners, crossings,
            \ route.source_y, gap_x[route.source_gap], exit_x, owner)
      call s:AddVertical(masks, owners, crossings,
            \ exit_x, route.source_y, route.trunk_y, owner)
      call s:AddHorizontal(masks, owners, crossings,
            \ route.trunk_y, exit_x, entry_x, owner)
      call s:AddVertical(masks, owners, crossings,
            \ entry_x, route.trunk_y, route.target_y, owner)
      call s:AddHorizontal(masks, owners, crossings,
            \ route.target_y, entry_x, end_x, owner)
      call s:SetArrow(masks, owners, crossings,
            \ route.target_y, end_x, 'right', owner)
    endif
  endfor

  let unicode = s:UseUnicode()
  for y in range(canvas_height)
    for x in range(total_width)
      if masks[y][x] != 0 && cells[y][x] ==# ' '
        let cells[y][x] = s:MaskGlyph(masks[y][x], crossings[y][x], unicode)
      endif
    endfor
  endfor
  let base_line = len(lines)
  for y in range(canvas_height)
    let text = substitute(join(cells[y], ''), ' \+$', '', '')
    call add(lines, text)
  endfor
  while !empty(lines) && lines[-1] =~# '^\s*$'
    call remove(lines, -1)
  endwhile
  for block in blocks
    for row_y in range(block.top_y, block.bottom_y)
      let start_byte = s:ByteColumn(cells[row_y], block.x)
      let row_text = join(cells[row_y][block.x : block.x + block.width - 1], '')
      let item = {
            \ 'kind': block.kind, 'key': 'block:' . block.id,
            \ 'comp': block.id, 'label': block.label,
            \ 'line': base_line + row_y + 1,
            \ 'col': start_byte,
            \ 'end_col': start_byte + strlen(row_text) - 1}
      if block.kind ==# 'module'
        let item.module = block.label
      endif
      call add(items, item)
    endfor
  endfor
  call s:AddConnectionLines(lines, items, internal, portals, a:model, chars)
  call s:RenderBuffer(lines, items, a:winid)
endfunction

function! s:RenderOverview(model, winid) abort
  let chars = s:Chars()
  let lines = []
  let items = []
  call s:AddLine(lines, items,
        \ 'Oberon Graph: ' . len(a:model.modules) . ' modules, ' . len(a:model.pages) . ' pages', {})
  call s:AddLine(lines, items, 'Enter: open  Backspace: back', {})
  call s:AddLine(lines, items, '', {})
  call s:AddLine(lines, items, 'Pages:', {})

  let title_by_key = {}
  for page in a:model.pages
    let title_by_key[page.key] = page.title
    let page_count = len(page.comps)
    let suffix = page.kind ==# 'external' ? ' external' : ' modules'
    call s:AddLine(lines, items,
          \ '  [' . page.title . '] (' . page_count . suffix . ')',
          \ {'kind': 'page', 'key': 'page:' . page.key, 'page': page.key})
  endfor

  call s:AddLine(lines, items, '', {})
  call s:AddLine(lines, items, 'Page connections:', {})
  let page_edges = {}
  for edge in a:model.edges
    let source = a:model.comps[edge.from_comp].page_key
    let target = a:model.comps[edge.to_comp].page_key
    if source !=# target
      let key = source . "\t" . target
      if !has_key(page_edges, key)
        let page_edges[key] = {
              \ 'source': source, 'target': target,
              \ 'from_label': get(title_by_key, source, source),
              \ 'to_label': get(title_by_key, target, target)}
      endif
    endif
  endfor
  let page_edge_list = values(page_edges)
  call sort(page_edge_list, function('s:CompareEdgeLabels'))
  if empty(page_edge_list)
    call s:AddLine(lines, items, '  (none)', {})
  endif
  for edge in page_edge_list
    call s:AddLine(lines, items,
          \ '  ' . edge.from_label . chars.arrow . edge.to_label . '  [' . edge.to_label . ']',
          \ {'kind': 'portal', 'key': 'portal:' . edge.source . ':' . edge.target,
          \  'target_page': edge.target, 'target_comp': ''})
  endfor

  call s:RenderBuffer(lines, items, a:winid)
endfunction

function! s:ModuleItem(module, key_prefix) abort
  return {
        \ 'kind': 'module', 'key': a:key_prefix . a:module,
        \ 'module': a:module, 'label': a:module,
        \ 'file': oberon#index#FindModule(a:module)}
endfunction

function! s:RenderCyclePage(comp, model, winid) abort
  let chars = s:Chars()
  let lines = []
  let items = []
  call s:AddLine(lines, items, 'Oberon Graph: ' . a:comp.label, {})
  call s:AddLine(lines, items, 'Enter: open module  Backspace: back', {})
  call s:AddLine(lines, items, '', {})
  call s:AddLine(lines, items, 'Modules:', {})
  for module in a:comp.modules
    call s:AddLine(lines, items, '  [' . module . ']',
          \ s:ModuleItem(module, 'module:'))
  endfor

  call s:AddLine(lines, items, '', {})
  call s:AddLine(lines, items, 'Cycle connections:', {})
  let cycle_lines = []
  for edge in a:model.edges
    if edge.from_comp ==# a:comp.id && edge.to_comp ==# a:comp.id
      call add(cycle_lines, '  ' . edge.from_module . chars.arrow . edge.to_module)
    endif
  endfor
  call sort(cycle_lines)
  if empty(cycle_lines)
    call s:AddLine(lines, items, '  (none)', {})
  else
    for line in cycle_lines
      call s:AddLine(lines, items, line, {})
    endfor
  endif

  call s:AddLine(lines, items, '', {})
  call s:AddLine(lines, items, 'Outgoing:', {})
  let outgoing = {}
  for edge in a:model.edges
    if edge.from_comp ==# a:comp.id && edge.to_comp !=# a:comp.id
      let target = a:model.comps[edge.to_comp]
      let key = edge.from_module . "\t" . edge.to_comp
      if !has_key(outgoing, key)
        let outgoing[key] = {
              \ 'from_label': edge.from_module, 'to_label': target.label,
              \ 'to_comp': target.id, 'target_page': target.page_key,
              \ 'from': a:comp.id}
      endif
    endif
  endfor
  let outgoing_list = values(outgoing)
  call sort(outgoing_list, function('s:CompareEdgeLabels'))
  if empty(outgoing_list)
    call s:AddLine(lines, items, '  (none)', {})
  endif
  for edge in outgoing_list
    let page_title = s:PageTitleForKey(a:model, edge.target_page)
    call s:AddLine(lines, items,
          \ '  ' . edge.from_label . chars.arrow . edge.to_label . '  [' . page_title . ']',
          \ {'kind': 'portal', 'key': 'out:' . edge.from . ':' . edge.to_comp,
          \  'target_page': edge.target_page, 'target_comp': edge.to_comp})
  endfor

  call s:AddLine(lines, items, '', {})
  call s:AddLine(lines, items, 'Incoming:', {})
  let incoming = {}
  for edge in a:model.edges
    if edge.to_comp ==# a:comp.id && edge.from_comp !=# a:comp.id
      let source = a:model.comps[edge.from_comp]
      let key = edge.from_comp . "\t" . edge.to_module
      if !has_key(incoming, key)
        let incoming[key] = {
              \ 'from_label': source.label, 'to_label': edge.to_module,
              \ 'from_comp': source.id, 'target_page': source.page_key,
              \ 'from': source.id}
      endif
    endif
  endfor
  let incoming_list = values(incoming)
  call sort(incoming_list, function('s:CompareEdgeLabels'))
  if empty(incoming_list)
    call s:AddLine(lines, items, '  (none)', {})
  endif
  for edge in incoming_list
    let page_title = s:PageTitleForKey(a:model, edge.target_page)
    call s:AddLine(lines, items,
          \ '  ' . edge.from_label . chars.arrow . edge.to_label . '  [' . page_title . ']',
          \ {'kind': 'portal', 'key': 'in:' . edge.from_comp . ':' . edge.to_label,
          \  'target_page': edge.target_page, 'target_comp': edge.from_comp})
  endfor

  call s:RenderBuffer(lines, items, a:winid)
endfunction

function! s:RenderExternalPage(model, winid) abort
  let chars = s:Chars()
  let lines = []
  let items = []
  call s:AddLine(lines, items, 'Oberon Graph: External', {})
  call s:AddLine(lines, items, 'Enter: follow importer  Backspace: back', {})
  call s:AddLine(lines, items, '', {})
  let externals = []
  for page in a:model.pages
    if page.kind ==# 'external'
      let externals = page.comps
    endif
  endfor
  if empty(externals)
    call s:AddLine(lines, items, 'No unresolved imports.', {})
    call s:RenderBuffer(lines, items, a:winid)
    return
  endif

  for comp_id in externals
    let comp = a:model.comps[comp_id]
    call s:AddLine(lines, items, '  ' . comp.label,
          \ {'kind': 'external', 'key': 'block:' . comp.id, 'comp': comp.id,
          \  'label': comp.label})
    let importers = {}
    for edge in a:model.edges
      if edge.to_comp ==# comp_id
        let source_comp = a:model.comps[edge.from_comp]
        let key = edge.from_comp
        if !has_key(importers, key)
          let importers[key] = {
                \ 'from_label': edge.from_module, 'to_label': comp.label,
                \ 'from_comp': source_comp.id, 'target_page': source_comp.page_key,
                \ 'from': source_comp.id}
        endif
      endif
    endfor
    let importer_list = values(importers)
    call sort(importer_list, function('s:CompareEdgeLabels'))
    call s:AddLine(lines, items, '    Imported by:', {})
    for edge in importer_list
      let page_title = s:PageTitleForKey(a:model, edge.target_page)
      call s:AddLine(lines, items,
            \ '      ' . edge.from_label . chars.arrow . edge.to_label . '  [' . page_title . ']',
            \ {'kind': 'portal', 'key': 'importer:' . comp_id . ':' . edge.from_comp,
            \  'target_page': edge.target_page, 'target_comp': edge.from_comp})
    endfor
  endfor
  call s:RenderBuffer(lines, items, a:winid)
endfunction

function! s:RenderBuffer(lines, items, winid) abort
  let winid = a:winid
  if winid == 0
    return
  endif
  let current = win_getid()
  if current != winid
    call win_gotoid(winid)
  endif
  let bufnr = bufnr('%')
  setlocal modifiable
  silent %delete _
  call setline(1, a:lines)
  setlocal nomodifiable
  call setbufvar(bufnr, 'oberon_graph_items', a:items)
  if current != winid && win_id2win(current) > 0
    call win_gotoid(current)
  endif
endfunction

function! s:PageKeyExists(page_key) abort
  if a:page_key ==# 'overview' || a:page_key ==# 'external'
    return 1
  endif
  if exists('b:oberon_graph_pages') && has_key(b:oberon_graph_pages, a:page_key)
    return 1
  endif
  if exists('b:oberon_graph_model')
    if a:page_key =~# '^cycle:' && has_key(b:oberon_graph_model.comps, strpart(a:page_key, 6))
      return 1
    endif
    for page in b:oberon_graph_model.pages
      if page.key ==# a:page_key
        return 1
      endif
    endfor
  endif
  return 0
endfunction

function! s:CurrentItemKey() abort
  let line_number = line('.')
  for item in get(b:, 'oberon_graph_items', [])
    if item.line == line_number
      return item.key
    endif
  endfor
  return ''
endfunction

function! s:RestoreCursor(key) abort
  let items = get(b:, 'oberon_graph_items', [])
  if !empty(a:key)
    for item in items
      if item.key ==# a:key
        call cursor(item.line, 1)
        return
      endif
    endfor
  endif
  if !empty(items)
    call cursor(1, 1)
  endif
endfunction

function! s:RenderPage(page_key, focus_key) abort
  let winid = s:GraphWindow()
  if winid == 0
    return
  endif
  let current = win_getid()
  if current != winid
    call win_gotoid(winid)
  endif
  let page_key = a:page_key
  let focus_key = a:focus_key
  if !s:PageKeyExists(page_key)
    let page_key = 'overview'
    let focus_key = ''
  endif
  let b:oberon_graph_page = page_key

  if page_key ==# 'overview'
    call s:RenderOverview(b:oberon_graph_model, winid)
  elseif page_key ==# 'external'
    call s:RenderExternalPage(b:oberon_graph_model, winid)
  elseif page_key =~# '^cycle:'
    let comp = b:oberon_graph_model.comps[strpart(page_key, 6)]
    call s:RenderCyclePage(comp, b:oberon_graph_model, winid)
  else
    let page = s:PageFor(page_key)
    let blocks = s:BlocksForComps(page.comps, b:oberon_graph_model)
    if len(blocks) > s:MaxBlocks()
      if page.mode ==# 'consumers'
        let blocks = s:SummarizeByConsumers(blocks, page_key, b:oberon_graph_model)
      else
        let blocks = s:SummarizeByLevel(blocks, page_key, b:oberon_graph_model)
      endif
    endif
    call s:RenderBlocks(page.title, blocks, b:oberon_graph_model, page.mode, winid,
          \ 'Oberon Graph')
  endif
  call s:RestoreCursor(focus_key)
  if current != winid && win_id2win(current) > 0
    call win_gotoid(current)
  endif
endfunction

function! s:PageFor(page_key) abort
  if has_key(b:oberon_graph_pages, a:page_key)
    return b:oberon_graph_pages[a:page_key]
  endif
  for page in b:oberon_graph_model.pages
    if page.key ==# a:page_key
      let b:oberon_graph_pages[a:page_key] = page
      return page
    endif
  endfor
  return {'key': a:page_key, 'title': a:page_key, 'kind': 'page', 'comps': [], 'mode': 'root'}
endfunction

function! s:RegisterPage(page_key, page) abort
  let b:oberon_graph_pages[a:page_key] = a:page
endfunction

function! s:PrepareModel() abort
  let b:oberon_graph_model = s:BuildModel()
  let b:oberon_graph_pages = {}
  let b:oberon_graph_group_specs = {}
  for page in b:oberon_graph_model.pages
    let page.mode = 'root'
    let b:oberon_graph_pages[page.key] = page
  endfor
endfunction

function! s:Navigate(target_page, target_comp) abort
  let history = get(b:, 'oberon_graph_history', [])
  call add(history, {'page': b:oberon_graph_page, 'key': s:CurrentItemKey()})
  let b:oberon_graph_history = history
  let b:oberon_graph_page = a:target_page
  let focus = empty(a:target_comp) ? '' : 'block:' . a:target_comp
  call s:RenderPage(a:target_page, focus)
endfunction

function! s:OpenModule(module) abort
  let file = oberon#index#FindModule(a:module)
  if empty(file)
    echo 'Oberon graph: source for ' . a:module . ' was not found'
    return
  endif
  let graphwin = s:GraphWindow()
  let source = s:FindSourceWindow(graphwin)
  if source == 0
    execute 'aboveleft split ' . fnameescape(file)
    return
  endif
  call win_gotoid(source)
  execute 'edit ' . fnameescape(file)
  call cursor(1, 1)
  silent! normal! zv
endfunction

function! s:OpenGraph(page_key, focus_key, reset_history, here_module) abort
  let graphwin = s:EnsureGraphWindow()
  call s:PrepareModel()
  if a:reset_history
    let b:oberon_graph_history = []
  endif
  let page_key = a:page_key
  let focus_key = a:focus_key
  if !empty(a:here_module)
    let page_key = s:RegisterHerePage(a:here_module)
    let focus_key = ''
  endif
  let b:oberon_graph_page = page_key
  call s:RenderPage(page_key, focus_key)
  call win_gotoid(graphwin)
endfunction

function! s:RegisterHerePage(module) abort
  let model = b:oberon_graph_model
  let root = model.module_comp[a:module]
  let selected = {root: 1}
  let frontier = [root]
  let depth = 0
  while depth < 2
    let next = []
    for comp_id in frontier
      for target in get(model.comp_out, comp_id, [])
        if model.comps[target].kind !=# 'external' && !has_key(selected, target)
          let selected[target] = 1
          call add(next, target)
        endif
      endfor
      for source in get(model.comp_in, comp_id, [])
        if model.comps[source].kind !=# 'external' && !has_key(selected, source)
          let selected[source] = 1
          call add(next, source)
        endif
      endfor
    endfor
    let frontier = next
    let depth += 1
  endwhile
  let comp_ids = sort(keys(selected))
  let page_key = 'here:' . a:module
  let page = {
        \ 'key': page_key, 'title': 'Here: ' . a:module . ' (2 hops)',
        \ 'kind': 'page', 'comps': comp_ids, 'mode': 'root'}
  call s:RegisterPage(page_key, page)
  return page_key
endfunction

function! oberon#graph#Open() abort
  call s:OpenGraph('overview', '', 1, '')
endfunction

function! oberon#graph#OpenHere() abort
  if &filetype !=# 'oberon'
    echo 'Oberon graph: current buffer is not an Oberon module'
    return
  endif
  let module = oberon#index#ModuleForBuffer(bufnr('%'))
  if empty(module)
    echo 'Oberon graph: current module was not found'
    return
  endif
  let graphwin = s:EnsureGraphWindow()
  call s:PrepareModel()
  if !has_key(b:oberon_graph_model.module_set, module)
    echo 'Oberon graph: module ' . module . ' is not in the project index'
    let b:oberon_graph_page = 'overview'
    call s:RenderPage('overview', '')
  else
    let b:oberon_graph_history = []
    let page_key = s:RegisterHerePage(module)
    let b:oberon_graph_page = page_key
    call s:RenderPage(page_key, '')
  endif
  call win_gotoid(graphwin)
endfunction

function! oberon#graph#Refresh() abort
  let winid = s:GraphWindow()
  if winid == 0
    return
  endif
  let current = win_getid()
  call win_gotoid(winid)
  let previous_page = get(b:, 'oberon_graph_page', 'overview')
  let previous_key = s:CurrentItemKey()
  call s:PrepareModel()
  if previous_page =~# '^here:'
    let module = strpart(previous_page, 5)
    if has_key(b:oberon_graph_model.module_set, module)
      let previous_page = s:RegisterHerePage(module)
    else
      let previous_page = 'overview'
    endif
  elseif previous_page =~# '^cycle:'
    if !has_key(b:oberon_graph_model.comps, strpart(previous_page, 6))
      let previous_page = 'overview'
    endif
  elseif !s:PageKeyExists(previous_page)
    let previous_page = 'overview'
  endif
  call s:RenderPage(previous_page, previous_key)
  if current != winid && win_id2win(current) > 0
    call win_gotoid(current)
  endif
endfunction

function! oberon#graph#IsOpen() abort
  return s:GraphWindow() != 0
endfunction

function! oberon#graph#Close() abort
  if !get(b:, 'oberon_graph', 0)
    return
  endif
  let winid = win_getid()
  let bufnr = bufnr('%')
  let source = s:FindSourceWindow(winid)
  if source != 0
    call win_gotoid(source)
  endif
  let win_number = win_id2win(winid)
  if win_number > 0
    if winnr('$') > 1
      execute win_number . 'close!'
    else
      enew
    endif
  endif
  if bufexists(bufnr) && empty(win_findbuf(bufnr))
    silent! execute 'bwipeout! ' . bufnr
  endif
endfunction

function! oberon#graph#Activate() abort
  let line_number = line('.')
  let column_number = col('.')
  let item = {}
  for candidate in get(b:, 'oberon_graph_items', [])
    if candidate.line != line_number
      continue
    endif
    if has_key(candidate, 'col') && has_key(candidate, 'end_col')
      if column_number >= candidate.col && column_number <= candidate.end_col
        let item = candidate
        break
      endif
    elseif empty(item)
      let item = candidate
    endif
  endfor
  if empty(item)
    return
  endif

  if item.kind ==# 'page'
    call s:Navigate(item.page, '')
  elseif item.kind ==# 'group'
    let spec = get(b:oberon_graph_group_specs, item.comp, {})
    if empty(spec)
      return
    endif
    let mode = spec.mode ==# 'level' ? 'consumers' : 'chunk'
    call s:RegisterPage(item.comp, {
          \ 'key': item.comp, 'title': spec.title, 'kind': 'page',
          \ 'comps': copy(spec.comps), 'mode': mode})
    call s:Navigate(item.comp, '')
  elseif item.kind ==# 'cycle'
    let comp = b:oberon_graph_model.comps[item.comp]
    call s:Navigate('cycle:' . item.comp, '')
  elseif item.kind ==# 'module'
    call s:OpenModule(item.module)
  elseif item.kind ==# 'portal'
    call s:Navigate(item.target_page, get(item, 'target_comp', ''))
  elseif item.kind ==# 'external'
    echo 'Oberon graph: external module ' . item.label
  endif
endfunction

function! oberon#graph#Back() abort
  let winid = s:GraphWindow()
  if winid == 0
    return
  endif
  let current = win_getid()
  if current != winid
    call win_gotoid(winid)
  endif
  if !exists('b:oberon_graph_history') || empty(b:oberon_graph_history)
    if current != winid && win_id2win(current) > 0
      call win_gotoid(current)
    endif
    return
  endif
  let entry = remove(b:oberon_graph_history, -1)
  call s:RenderPage(entry.page, entry.key)
  if current != winid && win_id2win(current) > 0
    call win_gotoid(current)
  endif
endfunction
