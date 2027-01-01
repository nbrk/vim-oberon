" Module dependency graph for Oberon projects.

let s:buffer_name = '[Oberon Graph]'
let s:max_label_width = 36
let s:graphviz_cache = {}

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

function! s:Reachable(winid) abort
  return a:winid != 0 && win_id2tabwin(a:winid)[0] > 0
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
  nnoremap <buffer> <silent> a :call oberon#graph#AddConnection()<CR>
  nnoremap <buffer> <silent> d :call oberon#graph#DeleteConnection()<CR>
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
  nnoremap <buffer> <silent> <CR> :call oberon#graph#Activate()<CR>
  nnoremap <buffer> <silent> <2-LeftMouse> :call oberon#graph#Activate()<CR>
  nnoremap <buffer> <silent> a :call oberon#graph#AddConnection()<CR>
  nnoremap <buffer> <silent> d :call oberon#graph#DeleteConnection()<CR>
  nnoremap <buffer> <silent> y :call oberon#graph#ConfirmPreview(1)<CR>
  nnoremap <buffer> <silent> n :call oberon#graph#ConfirmPreview(0)<CR>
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
  tabnew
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
  let relation = getwinvar(a:winid, 'oberon_preview_model', {})
  let source = get(relation, 'sourcewin', 0)
  let timer = getwinvar(a:winid, 'oberon_preview_timer', -1)
  if timer > 0 && exists('*timer_stop')
    call timer_stop(timer)
  endif
  let [tabnr, winnr] = win_id2tabwin(a:winid)
  if tabnr == 0
    return
  endif
  let timer = gettabvar(tabnr, 'oberon_preview_timer', -1)
  if timer > 0 && exists('*timer_stop')
    call timer_stop(timer)
  endif
  let tabwins = filter(getwininfo(), 'v:val.tabnr == tabnr')
  if len(tabwins) == 1
    execute 'tabclose! ' . tabnr
  elseif s:WindowFor(a:winid)
    call win_gotoid(a:winid)
    execute winnr . 'close!'
  endif
  let target = current == a:winid ? source : current
  if target != 0 && s:Reachable(target)
    call win_gotoid(target)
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
  unlet! b:oberon_graph_fallback
  let model = s:ArchitectureModel(a:spec)
  let blocks = []
  for comp_id in sort(keys(model.comps))
    if model.comps[comp_id].kind !=# 'external'
      let block = s:MakeBlock(model.comps[comp_id])
      let block.level = model.comps[comp_id].level
      call add(blocks, block)
    endif
  endfor
  let relation = getwinvar(a:winid, 'oberon_preview_model', {})
  let relation.spec = deepcopy(a:spec)
  if !has_key(relation, 'buffer')
    let relation.buffer = bufnr('%')
  endif
  call setwinvar(a:winid, 'oberon_preview_model', relation)
  if s:UseGraphviz()
    let bundle = s:GraphvizBundle('Architecture', 'Oberon Architect', blocks,
          \ model, a:winid)
    let bundle.kind = 'architect'
    let bundle.spec = copy(a:spec)
    call s:GraphvizRender(bundle)
    return
  endif
  call s:RenderBlocks('Architecture', blocks, model, 'root', a:winid,
        \ 'Oberon Architect')
endfunction

function! s:RenderLegacyArchitecture(bundle) abort
  let blocks = []
  for comp_id in sort(keys(a:bundle.model.comps))
    if a:bundle.model.comps[comp_id].kind !=# 'external'
      let block = s:MakeBlock(a:bundle.model.comps[comp_id])
      let block.level = a:bundle.model.comps[comp_id].level
      call add(blocks, block)
    endif
  endfor
  call s:RenderBlocks('Architecture', blocks, a:bundle.model, 'root',
        \ a:bundle.winid, 'Oberon Architect')
endfunction

function! oberon#graph#PreviewArchitecture(modules, edges) abort
  let previewwin = s:OpenPreviewWindow()
  let spec = {'modules': copy(a:modules), 'edges': copy(a:edges)}
  let sourcewin = win_getid()
  call setwinvar(previewwin, 'oberon_preview_model',
        \ {'spec': deepcopy(spec), 'buffer': bufnr('%'),
        \  'range': [0, 0], 'sourcewin': sourcewin})
  call s:RenderArchitecture(spec, previewwin)
  if s:Reachable(previewwin)
    call win_gotoid(previewwin)
    call cursor(1, 1)
  endif
  return previewwin
endfunction

function! oberon#graph#ClosePreview(winid) abort
  call s:ClosePreviewWindow(a:winid)
endfunction

function! oberon#graph#ConfirmPreview(confirmed) abort
  let winid = s:FindPreviewWindow()
  if winid == 0
    return
  endif
  call oberon#architect#ApplyPreview(winid, a:confirmed)
endfunction

function! s:PromptConnectionTarget(source) abort
  if exists('g:oberon_test_connection_target')
    let target = g:oberon_test_connection_target
  else
    let target = input('Import from ' . a:source . ' to: ')
  endif
  if empty(target)
    return ''
  endif
  let target = trim(target)
  if target !~# '\m^[A-Za-z][A-Za-z0-9_]*$'
    echo 'Oberon graph: invalid module name ' . target
    return ''
  endif
  if index(oberon#parser#Keywords(), target) >= 0
    echo 'Oberon graph: "' . target . '" is an Oberon keyword'
    return ''
  endif
  if target ==# a:source
    echo 'Oberon graph: a module cannot import itself'
    return ''
  endif
  return target
endfunction

function! s:SelectedModuleItem() abort
  let line_number = line('.')
  let column_number = col('.')
  for candidate in get(b:, 'oberon_graph_items', [])
    if candidate.line == line_number && candidate.kind ==# 'module'
      if has_key(candidate, 'col')
        if column_number >= candidate.col && column_number <= candidate.end_col
          return candidate
        endif
      else
        return candidate
      endif
    endif
  endfor
  return {}
endfunction

function! s:SelectedConnection() abort
  let line_number = line('.')
  for candidate in get(b:, 'oberon_graph_edit_items', [])
    if candidate.line == line_number && candidate.kind ==# 'connection'
      return candidate
    endif
  endfor
  return {}
endfunction

function! s:EditConnection(source, target, add) abort
  let file = oberon#index#FindModule(a:source)
  if empty(file)
    echo 'Oberon graph: source for ' . a:source . ' was not found'
    return
  endif
  let bufnr = bufnr(file)
  if bufnr <= 0
    execute 'silent badd ' . fnameescape(file)
    let bufnr = bufnr(file)
  endif
  if bufnr <= 0
    echo 'Oberon graph: could not locate buffer for ' . a:source
    return
  endif
  let had_changes = getbufvar(bufnr, '&modified')
  call bufload(bufnr)
  let data = oberon#index#BufferData(bufnr)
  let imports = get(data, 'imports', [])
  let existing = 0
  for item in imports
    if item.module ==# a:target
      let existing = 1
      break
    endif
  endfor
  if a:add && existing
    echo 'Oberon graph: ' . a:source . ' already imports ' . a:target
    return
  endif
  if !a:add && !existing
    echo 'Oberon graph: ' . a:source . ' does not import ' . a:target
    return
  endif
  let lines = getbufline(bufnr, 1, '$')
  let range = s:ImportRange(lines)
  if empty(range)
    if a:add
      call s:InsertImportClause(lines, [a:target])
    endif
  else
    let first = range[0]
    let last = range[1]
    let combined = s:JoinImportLines(lines, first, last)
    if a:add
      let combined = s:AddImportName(combined, a:target)
    else
      let combined = s:RemoveImportName(combined, a:target)
    endif
    call remove(lines, first - 1, last - 1)
    if combined !~# '^\s*IMPORT\s*;\s*$'
      call insert(lines, combined, first - 1)
    endif
  endif
  call setbufline(bufnr, 1, lines)
  if had_changes
    echo 'Oberon graph: updated ' . fnamemodify(file, ':t')
          \ . ' in memory (buffer already had unsaved changes)'
  elseif !getbufvar(bufnr, '&readonly') && getbufvar(bufnr, '&modifiable')
    call writefile(getbufline(bufnr, 1, '$'), file)
    call setbufvar(bufnr, '&modified', 0)
    call oberon#index#Clear()
  else
    echo 'Oberon graph: ' . fnamemodify(file, ':t') . ' is read-only'
  endif
  call oberon#graph#Refresh()
endfunction

function! s:ImportRange(lines) abort
  let first = 0
  let last = 0
  let in_import = 0
  for index in range(len(a:lines))
    let line = a:lines[index]
    if line =~# '^\s*IMPORT\b'
      let first = index + 1
      let last = index + 1
      let in_import = line !~# ';\s*$'
    elseif in_import
      let last = index + 1
      let in_import = line !~# ';\s*$'
    endif
  endfor
  return first > 0 ? [first, last] : []
endfunction

function! s:JoinImportLines(lines, first, last) abort
  let parts = []
  for line in a:lines[a:first - 1 : a:last - 1]
    call add(parts, trim(line))
  endfor
  let merged = substitute(join(parts, ' '), '\m^\s*IMPORT\s*', 'IMPORT ', '')
  return substitute(merged, '\s*;\s*$', ';', '')
endfunction

function! s:AddImportName(line, name) abort
  let body = substitute(a:line, '\m^\s*IMPORT\s*', '', '')
  let body = substitute(body, '\s*;\s*$', '', '')
  if empty(body)
    return 'IMPORT ' . a:name . ';'
  endif
  return 'IMPORT ' . body . ', ' . a:name . ';'
endfunction

function! s:RemoveImportName(line, name) abort
  let body = substitute(a:line, '\m^\s*IMPORT\s*', '', '')
  let body = substitute(body, '\s*;\s*$', '', '')
  let items = split(body, ',')
  let kept = []
  for item in items
    let item = trim(item)
    if empty(item)
      continue
    endif
    let module = item =~# ':=' ? trim(matchstr(item, ':=\s*\zs.*$')) : item
    if module !=# a:name
      call add(kept, item)
    endif
  endfor
  if empty(kept)
    return 'IMPORT ;'
  endif
  return 'IMPORT ' . join(kept, ', ') . ';'
endfunction

function! s:InsertImportClause(lines, names) abort
  let index = 0
  while index < len(a:lines) && a:lines[index] !~# '^\s*MODULE\b'
    let index += 1
  endwhile
  if index < len(a:lines)
    let index += 1
  endif
  call insert(a:lines, '', index)
  call insert(a:lines, 'IMPORT ' . join(a:names, ', ') . ';', index)
  if index + 2 < len(a:lines) && a:lines[index + 2] !~# '^\s*$'
    call insert(a:lines, '', index + 2)
  endif
endfunction

function! oberon#graph#AddConnection() abort
  if get(b:, 'oberon_graph_preview', 0)
    return oberon#architect#PreviewAddConnection()
  endif
  let module = s:SelectedModuleItem()
  if empty(module)
    echo 'Oberon graph: select a module block first'
    return
  endif
  let target = s:PromptConnectionTarget(module.module)
  if empty(target)
    return
  endif
  call s:EditConnection(module.module, target, 1)
endfunction

function! oberon#graph#DeleteConnection() abort
  if get(b:, 'oberon_graph_preview', 0)
    return oberon#architect#PreviewDeleteConnection()
  endif
  let connection = s:SelectedConnection()
  if empty(connection)
    echo 'Oberon graph: select a connection in Connections: below the diagram'
    return
  endif
  call s:EditConnection(connection.source, connection.target, 0)
endfunction

function! s:GraphvizEngine() abort
  let engine = tolower(get(g:, 'oberon_graph_engine', 'auto'))
  if index(['auto', 'graphviz', 'legacy'], engine) < 0
    return 'auto'
  endif
  return engine
endfunction

function! s:GraphvizAvailable() abort
  return executable(get(g:, 'oberon_graph_dot', 'dot'))
endfunction

function! s:UseGraphviz() abort
  let engine = s:GraphvizEngine()
  if engine ==# 'legacy'
    return 0
  endif
  if exists('b:oberon_graph_fallback') && b:oberon_graph_fallback
    return 0
  endif
  return s:GraphvizAvailable()
endfunction

function! s:DotQuote(text) abort
  return '"' . escape(a:text, '\"') . '"'
endfunction

function! s:GraphvizBundle(title, header, blocks, model, winid) abort
  let node_blocks = {}
  for block in a:blocks
    let node_blocks[block.id] = block
  endfor
  let [internal, portals] = s:EdgesForBlocks(a:blocks, a:model)
  let edge_list = []
  for edge in internal
    call add(edge_list, {'from': edge.from, 'to': edge.to,
          \ 'to_comp': edge.to, 'external': 0})
  endfor
  for edge in portals
    call add(edge_list, {'from': edge.from, 'to': edge.to_comp,
          \ 'to_comp': edge.to_comp, 'external': 1})
  endfor
  let page_comps = {}
  for block in a:blocks
    if has_key(a:model.comps, block.id)
      let page_comps[block.id] = 1
      for comp_id in block.comps
        if !has_key(page_comps, comp_id)
          let page_comps[comp_id] = 1
        endif
      endfor
    endif
  endfor
  return {
        \ 'title': a:title, 'header': a:header, 'blocks': a:blocks,
        \ 'node_blocks': node_blocks, 'internal': internal, 'portals': portals,
        \ 'edges': edge_list, 'model': deepcopy(a:model), 'winid': a:winid,
        \ 'sync': 0, 'kind': 'page',
        \ 'cache_key': a:title . "\t" . a:header . "\t"
        \   . string(map(copy(a:blocks), '[v:val.id, v:val.label, v:val.kind]'))
        \   . "\t" . string(edge_list)
        \   . "\t" . winwidth(a:winid) . 'x' . winheight(a:winid)
        \   . "\t" . get(g:, 'oberon_graph_ascii', 0)}
endfunction

function! s:GraphvizDOT(bundle) abort
  let lines = ['digraph OberonGraph {', '  rankdir=TB;', '  splines=ortho;',
        \ '  graph [pad="0.2", nodesep="0.25", ranksep="0.35"];',
        \ '  node [shape=box, fontname="monospace", fontsize=10];',
        \ '  edge [arrowsize=0.6];']
  let ids = {}
  let index = 0
  for block in a:bundle.blocks
    let id = 'n' . index
    let ids[block.id] = id
    if block.kind ==# 'module' || block.kind ==# 'cycle'
      call add(lines, '  ' . id . ' [label=' . s:DotQuote(block.label) . '];')
    elseif block.kind ==# 'group'
      call add(lines, '  ' . id . ' [label=' . s:DotQuote(block.label)
            \ . ', style=dashed];')
    elseif block.kind ==# 'external'
      call add(lines, '  ' . id . ' [label=' . s:DotQuote(block.label)
            \ . ', style=dashed];')
    else
      call add(lines, '  ' . id . ' [label=' . s:DotQuote(block.label) . '];')
    endif
    let index += 1
  endfor
  let edge_ids = {}
  let edge_index = 0
  for edge in a:bundle.edges
    if !has_key(ids, edge.from) || !has_key(ids, edge.to)
      continue
    endif
    let key = edge.from . "\t" . edge.to
    if has_key(edge_ids, key)
      continue
    endif
    let edge_ids[key] = 'e' . edge_index
    let attrs = 'id="e' . edge_index . '"'
    if edge.external
      let attrs .= ', style=dashed'
    endif
    call add(lines, '  ' . ids[edge.from] . ' -> ' . ids[edge.to]
          \ . ' [' . attrs . '];')
    let edge_index += 1
  endfor
  call add(lines, '}')
  return join(lines, "\n")
endfunction

function! s:ParsePlainLine(line) abort
  let tokens = []
  let pos = 0
  let length = strlen(a:line)
  while pos < length
    while pos < length && a:line[pos] =~# '\s'
      let pos += 1
    endwhile
    if pos >= length
      break
    endif
    if a:line[pos] ==# '"'
      let pos += 1
      let value = ''
      while pos < length
        if a:line[pos] ==# '\\' && pos + 1 < length
          let value .= a:line[pos + 1]
          let pos += 2
        elseif a:line[pos] ==# '"'
          let pos += 1
          break
        else
          let value .= a:line[pos]
          let pos += 1
        endif
      endwhile
      call add(tokens, value)
    else
      let start = pos
      while pos < length && a:line[pos] !~# '\s'
        let pos += 1
      endwhile
      call add(tokens, strpart(a:line, start, pos - start))
    endif
  endwhile
  return tokens
endfunction

function! s:ParsePlain(output) abort
  let graph = {'width': 0, 'height': 0, 'nodes': [], 'edges': []}
  for line in split(a:output, "\n")
    if line =~# '^graph '
      let tokens = split(line)
      if len(tokens) >= 4
        let graph.width = str2float(tokens[2])
        let graph.height = str2float(tokens[3])
      endif
    elseif line =~# '^node '
      let tokens = s:ParsePlainLine(line)
      if len(tokens) >= 6
        call add(graph.nodes, {
              \ 'id': tokens[1], 'x': str2float(tokens[2]),
              \ 'y': str2float(tokens[3]), 'w': str2float(tokens[4]),
              \ 'h': str2float(tokens[5]),
              \ 'label': len(tokens) > 6 ? tokens[6] : tokens[1]})
      endif
    elseif line =~# '^edge '
      let tokens = s:ParsePlainLine(line)
      if len(tokens) >= 4
        let point_count = str2nr(tokens[3])
        let points = []
        let index = 0
        while index + 1 < point_count * 2 && 4 + index + 1 < len(tokens)
          call add(points, [str2float(tokens[4 + index]),
                \ str2float(tokens[4 + index + 1])])
          let index += 2
        endwhile
        call add(graph.edges, {
              \ 'from': tokens[1], 'to': tokens[2], 'points': points})
      endif
    endif
  endfor
  return graph
endfunction

function! s:GraphvizMap(bundle, graph) abort
  let node_by_id = {}
  for node in a:graph.nodes
    let node_by_id[node.id] = node
  endfor
  let blocks = []
  let id_by_block = {}
  let index = 0
  for block in a:bundle.blocks
    let id = 'n' . index
    let id_by_block[block.id] = id
    let mapped = copy(block)
    let mapped.graphviz_id = id
    let node = get(node_by_id, id, {})
    let mapped.found = !empty(node)
    let mapped.w = get(node, 'w', 0.0)
    let mapped.h = get(node, 'h', 0.0)
    let mapped.x = get(node, 'x', 0.0)
    let mapped.y = get(node, 'y', 0.0)
    let mapped.label = get(node, 'label', '')
    if get(mapped, 'label', '') ==# ''
      let mapped.label = block.label
    endif
    call add(blocks, mapped)
    let index += 1
  endfor
  return {'nodes': blocks, 'edges': a:graph.edges, 'id_by_block': id_by_block}
endfunction

function! s:GraphvizScale(graph, width, height) abort
  let gwidth = a:graph.width
  let gheight = a:graph.height
  if gwidth < 1.0
    let gwidth = 1.0
  endif
  if gheight < 1.0
    let gheight = 1.0
  endif
  let avail_w = a:width - 2
  if avail_w < 20
    let avail_w = 20
  endif
  let avail_h = a:height - 2
  if avail_h < 6
    let avail_h = 6
  endif
  let sx = (avail_w + 0.0) / gwidth
  if sx < 1.0
    let sx = 1.0
  elseif sx > 4.0
    let sx = 4.0
  endif
  let sy = (avail_h + 0.0) / gheight
  if sy < 0.5
    let sy = 0.5
  elseif sy > 2.0
    let sy = 2.0
  endif
  return [sx, sy]
endfunction

function! s:GraphvizBoxLines(label, width, chars) abort
  let fitted = s:FitLabel(a:label, max([1, a:width - 4]))
  let inner = max([1, a:width - 4])
  let top = a:chars.tl . repeat(a:chars.h, a:width - 2) . a:chars.tr
  let mid = a:chars.v . ' ' . s:PadRight(fitted, inner) . ' ' . a:chars.v
  let bottom = a:chars.bl . repeat(a:chars.h, a:width - 2) . a:chars.br
  return [top, mid, bottom]
endfunction

function! s:GraphvizPathPoints(edge, coords) abort
  let points = []
  for point in a:edge.points
    call add(points, s:GraphvizToCell(a:coords, point[0], point[1]))
  endfor
  return points
endfunction

function! s:GraphvizToCell(coords, x, y) abort
  return [
        \ a:coords.offset_x + float2nr(round(a:x * a:coords.sx)),
        \ a:coords.offset_y + float2nr(round((a:coords.graph.height - a:y) * a:coords.sy))]
endfunction

function! s:GraphvizGrid(width, height) abort
  let cells = []
  for row in range(a:height)
    call add(cells, repeat([' '], a:width))
  endfor
  return cells
endfunction

function! s:DrawLine(cells, x1, y1, x2, y2, unicode) abort
  let dx = abs(a:x2 - a:x1)
  let dy = abs(a:y2 - a:y1)
  let sx = a:x1 < a:x2 ? 1 : -1
  let sy = a:y1 < a:y2 ? 1 : -1
  let err = dx - dy
  let x = a:x1
  let y = a:y1
  while 1
    if y >= 0 && y < len(a:cells) && x >= 0 && x < len(a:cells[y])
      if a:cells[y][x] ==# ' '
        let a:cells[y][x] = (dx >= dy) ? (a:unicode ? '─' : '-') : (a:unicode ? '│' : '|')
      endif
    endif
    if x == a:x2 && y == a:y2
      break
    endif
    let e2 = 2 * err
    if e2 > -dy
      let err -= dy
      let x += sx
    endif
    if e2 < dx
      let err += dx
      let y += sy
    endif
  endwhile
endfunction

function! s:GraphvizGlyph(cells, x, y, mask, unicode) abort
  if a:y < 0 || a:y >= len(a:cells) || a:x < 0 || a:x >= len(a:cells[a:y])
    return
  endif
  let current = a:cells[a:y][a:x]
  let bits = 0
  if current ==# (a:unicode ? '│' : '|')
    let bits = 3
  elseif current ==# (a:unicode ? '─' : '-')
    let bits = 12
  elseif current ==# 'v'
    let bits = 3
  endif
  let merged = or(bits, a:mask)
  let glyphs = {
        \ 0: ' ',
        \ 1: a:unicode ? '│' : '|', 2: a:unicode ? '│' : '|',
        \ 3: a:unicode ? '│' : '|',
        \ 4: a:unicode ? '─' : '-', 8: a:unicode ? '─' : '-',
        \ 12: a:unicode ? '─' : '-',
        \ 5: a:unicode ? '┘' : '+', 9: a:unicode ? '└' : '+',
        \ 6: a:unicode ? '┐' : '+', 10: a:unicode ? '┌' : '+',
        \ 7: a:unicode ? '┤' : '+', 11: a:unicode ? '├' : '+',
        \ 13: a:unicode ? '┴' : '+', 14: a:unicode ? '┬' : '+',
        \ 15: a:unicode ? '┼' : '+'}
  let a:cells[a:y][a:x] = get(glyphs, string(merged),
        \ a:unicode ? '┼' : '+')
endfunction

function! s:GraphvizSegment(cells, x1, y1, x2, y2, unicode) abort
  if a:x1 == a:x2 && a:y1 == a:y2
    return
  endif
  if a:y1 == a:y2
    let left = min([a:x1, a:x2])
    let right = max([a:x1, a:x2])
    call s:GraphvizGlyph(a:cells, left, a:y1, 4, a:unicode)
    let x = left + 1
    while x < right
      call s:GraphvizGlyph(a:cells, x, a:y1, 12, a:unicode)
      let x += 1
    endwhile
    call s:GraphvizGlyph(a:cells, right, a:y1, 8, a:unicode)
  elseif a:x1 == a:x2
    let top = min([a:y1, a:y2])
    let bottom = max([a:y1, a:y2])
    call s:GraphvizGlyph(a:cells, a:x1, top, 2, a:unicode)
    let y = top + 1
    while y < bottom
      call s:GraphvizGlyph(a:cells, a:x1, y, 3, a:unicode)
      let y += 1
    endwhile
    call s:GraphvizGlyph(a:cells, a:x1, bottom, 1, a:unicode)
  endif
endfunction

function! s:CompareFloatDesc(left, right) abort
  if a:left == a:right
    return 0
  endif
  return a:left > a:right ? -1 : 1
endfunction

function! s:CompareByTarget(edges, info, a, b) abort
  let left = a:info[a:edges[a:a].to].gx
  let right = a:info[a:edges[a:b].to].gx
  if left == right
    return a:a - a:b
  endif
  return left < right ? -1 : 1
endfunction

function! s:CompareBySource(edges, info, a, b) abort
  let left = a:info[a:edges[a:a].from].gx
  let right = a:info[a:edges[a:b].from].gx
  if left == right
    return a:a - a:b
  endif
  return left < right ? -1 : 1
endfunction

function! s:CompareScoredChannel(a, b) abort
  if a:a[0] != a:b[0]
    return a:a[0] - a:b[0]
  endif
  if a:a[1] != a:b[1]
    return a:a[1] - a:b[1]
  endif
  return a:a[2] - a:b[2]
endfunction

function! s:CompareGapSegment(a, b) abort
  if a:a.kind !=# a:b.kind
    let order = {'src': 0, 'adj': 1, 'dst': 2}
    return get(order, a:a.kind, 3) - get(order, a:b.kind, 3)
  endif
  let a_left = min([a:a.x1, a:a.x2])
  let b_left = min([a:b.x1, a:b.x2])
  if a_left == b_left
    return 0
  endif
  return a_left < b_left ? -1 : 1
endfunction

function! s:GraphvizOverlaps(intervals, left, right) abort
  for interval in a:intervals
    if !(a:right + 1 < interval[0] || interval[1] + 1 < a:left)
      return 1
    endif
  endfor
  return 0
endfunction

function! s:CompareInfoLeft(info, left, right) abort
  return a:info[a:left].left - a:info[a:right].left
endfunction

function! s:GraphvizResolveRows(info, gids, ranks, offset_x) abort
  for rank in range(len(a:ranks))
    let row = sort(filter(copy(a:gids), 'a:info[v:val].rank == ' . rank),
          \ function('s:CompareInfoLeft', [a:info]))
    let cursor = a:offset_x
    for gid in row
      if a:info[gid].left < cursor
        let a:info[gid].left = cursor
      endif
      let a:info[gid].cx = a:info[gid].left + a:info[gid].bw / 2
      let cursor = a:info[gid].left + a:info[gid].bw + 2
    endfor
  endfor
endfunction

function! s:GraphvizRowBounds(info, gids, ranks, rank, gid, offset_x) abort
  let row = sort(filter(copy(a:gids), 'a:info[v:val].rank == ' . a:rank),
        \ function('s:CompareInfoLeft', [a:info]))
  let pos = index(row, a:gid)
  let lo = a:offset_x
  if pos > 0
    let prev = a:info[row[pos - 1]]
    let lo = prev.left + prev.bw + 2
  endif
  let hi = 1000
  if pos < len(row) - 1
    let next = a:info[row[pos + 1]]
    let hi = next.left - 2
  endif
  return [lo, hi]
endfunction

function! s:GraphvizDraw(bundle, graph, mapped, winid) abort
  let chars = s:Chars()
  let unicode = s:UseUnicode()
  let offset_x = 2
  let offset_y = 2

  let info = {}
  for block in a:mapped.nodes
    let gid = get(block, 'graphviz_id', '')
    if empty(gid)
      continue
    endif
    let info[gid] = {'block': block, 'gx': block.x, 'gy': block.y,
          \ 'rank': 0, 'indeg': 0, 'outdeg': 0, 'cx': 0, 'left': 0, 'bw': 0}
  endfor
  if empty(info)
    return
  endif

  let levels = []
  for gid in keys(info)
    let y = info[gid].gy
    let found = 0
    for value in levels
      if abs(value - y) < 0.01
        let found = 1
        break
      endif
    endfor
    if !found
      call add(levels, y)
    endif
  endfor
  call sort(levels, function('s:CompareFloatDesc'))
  let gids = keys(info)
  for gid in gids
    let index = 0
    while index < len(levels)
      if abs(levels[index] - info[gid].gy) < 0.01
        let info[gid].rank = index
        break
      endif
      let index += 1
    endwhile
  endfor

  let edges = a:mapped.edges
  let edge_list = []
  let adjacency = {}
  for gid in gids
    let adjacency[gid] = []
  endfor
  for index in range(len(edges))
    let edge = edges[index]
    if !has_key(info, edge.from) || !has_key(info, edge.to)
      continue
    endif
    let info[edge.from].outdeg += 1
    let info[edge.to].indeg += 1
    call add(adjacency[edge.from], edge.to)
    call add(adjacency[edge.to], edge.from)
    call add(edge_list, index)
  endfor

  for gid in gids
    let block = info[gid].block
    let label_w = strdisplaywidth(s:FitLabel(block.label, s:max_label_width)) + 4
    let ports_w = max([info[gid].indeg, info[gid].outdeg]) + 2
    let info[gid].bw = max([label_w, ports_w, 8])
  endfor

  let sx = 10
  let gi = 0
  while gi < len(gids)
    let gj = gi + 1
    while gj < len(gids)
      if info[gids[gi]].rank == info[gids[gj]].rank
        let dx = abs(info[gids[gi]].gx - info[gids[gj]].gx)
        if dx > 0.001
          let need = (info[gids[gi]].bw + info[gids[gj]].bw) / 2.0 + 2.0
          let wanted = float2nr(ceil(need / dx))
          if wanted > sx
            let sx = wanted
          endif
        endif
      endif
      let gj += 1
    endwhile
    let gi += 1
  endwhile
  if sx > 30
    let sx = 30
  endif

  for gid in gids
    let info[gid].cx = offset_x + float2nr(round(info[gid].gx * sx))
    let info[gid].left = info[gid].cx - info[gid].bw / 2
  endfor
  call s:GraphvizResolveRows(info, gids, levels, offset_x)

  for iteration in range(4)
    for gid in gids
      let neighbors = adjacency[gid]
      if empty(neighbors)
        continue
      endif
      let wanted = []
      for neighbor in neighbors
        call add(wanted, info[neighbor].cx)
      endfor
      call sort(wanted, 'n')
      let target = wanted[len(wanted) / 2]
      if target == info[gid].cx
        continue
      endif
      let bounds = s:GraphvizRowBounds(info, gids, levels,
            \ info[gid].rank, gid, offset_x)
      let half = info[gid].bw / 2
      let cx = target
      if cx < bounds[0] + half
        let cx = bounds[0] + half
      endif
      if cx > bounds[1] - half
        let cx = bounds[1] - half
      endif
      let info[gid].left = cx - half
      let info[gid].cx = cx
    endfor
    call s:GraphvizResolveRows(info, gids, levels, offset_x)
  endfor

  for gid in gids
    if empty(adjacency[gid])
      continue
    endif
    let centers = []
    for neighbor in adjacency[gid]
      call add(centers, info[neighbor].cx)
    endfor
    let bounds = s:GraphvizRowBounds(info, gids, levels,
          \ info[gid].rank, gid, offset_x)
    let left = info[gid].left
    let right = info[gid].left + info[gid].bw - 1
    for center in centers
      if center < left
        let left = center
      endif
      if center > right
        let right = center
      endif
    endfor
    if left >= bounds[0] && right <= bounds[1]
          \ && right - left + 1 <= 2 * len(info[gid].block.label) + 20
      let info[gid].left = left
      let info[gid].bw = right - left + 1
    endif
  endfor
  call s:GraphvizResolveRows(info, gids, levels, offset_x)

  let edge_src = {}
  let edge_dst = {}
  let edge_channel = {}
  for edge_index in edge_list
    let edge = edges[edge_index]
    let source = info[edge.from]
    let target = info[edge.to]
    let lo = max([source.left + 1, target.left + 1])
    let hi = min([source.left + source.bw - 2, target.left + target.bw - 2])
    if lo <= hi
      let x = (source.cx + target.cx) / 2
      let x = min([max([x, lo]), hi])
      let edge_src[edge_index] = x
      let edge_dst[edge_index] = x
      let edge_channel[edge_index] = x
    else
      let edge_src[edge_index] = source.cx
      let edge_dst[edge_index] = target.cx
      let edge_channel[edge_index] = source.cx
    endif
  endfor

  let max_x = offset_x
  for gid in gids
    if info[gid].left + info[gid].bw + 4 > max_x
      let max_x = info[gid].left + info[gid].bw + 4
    endif
  endfor

  let channels = {}
  let routes = []
  for edge_index in edge_list
    let edge = edges[edge_index]
    let source = info[edge.from]
    let target = info[edge.to]
    let sr = source.rank
    let tr = target.rank
    if sr >= tr
      continue
    endif
    let sxp = edge_src[edge_index]
    let dxp = edge_dst[edge_index]
    let channel = edge_channel[edge_index]
    if sxp != dxp
      let lo = min([sxp, dxp])
      let hi = max([sxp, dxp])
      let scored = []
      for candidate in range(offset_x, max_x + 24)
        let blocked = 0
        for gid in gids
          if info[gid].rank > sr && info[gid].rank < tr
            if info[gid].left <= candidate && candidate <= info[gid].left + info[gid].bw - 1
              let blocked = 1
              break
            endif
          endif
        endfor
        if blocked
          continue
        endif
        for used in get(channels, candidate, [])
          if !(tr < used[0] || used[1] < sr)
            let blocked = 1
            break
          endif
        endfor
        if blocked
          continue
        endif
        let inside = candidate >= lo && candidate <= hi
        let dist = abs(candidate - sxp) + abs(candidate - dxp)
        call add(scored, [inside ? 0 : 1, dist, candidate])
      endfor
      if empty(scored)
        let channel = sxp
      else
        call sort(scored, function('s:CompareScoredChannel'))
        let channel = scored[0][2]
      endif
    endif
    if !has_key(channels, channel)
      let channels[channel] = []
    endif
    call add(channels[channel], [sr, tr])
    call add(routes, {'edge_index': edge_index, 'from': edge.from, 'to': edge.to,
          \ 'sr': sr, 'tr': tr, 'sxp': sxp, 'dxp': dxp, 'channel': channel})
  endfor

  let gap_count = len(levels) - 1
  let gap_segments = {}
  for gap in range(gap_count)
    let gap_segments[gap] = []
  endfor
  for route in routes
    if route.tr == route.sr + 1
      if route.sxp != route.dxp
        call add(gap_segments[route.sr], {
              \ 'route': route, 'kind': 'adj',
              \ 'x1': route.sxp, 'x2': route.dxp})
      endif
    else
      if route.sxp != route.channel
        call add(gap_segments[route.sr], {
              \ 'route': route, 'kind': 'src',
              \ 'x1': route.sxp, 'x2': route.channel})
      endif
      if route.channel != route.dxp
        call add(gap_segments[route.tr - 1], {
              \ 'route': route, 'kind': 'dst',
              \ 'x1': route.channel, 'x2': route.dxp})
      endif
    endif
  endfor

  let gap_rows = {}
  for gap in range(gap_count)
    let segments = gap_segments[gap]
    call sort(segments, function('s:CompareGapSegment'))
    let row_intervals = []
    for segment in segments
      let left = min([segment.x1, segment.x2])
      let right = max([segment.x1, segment.x2])
      let row = -1
      let index = 0
      while index < len(row_intervals)
        if !s:GraphvizOverlaps(row_intervals[index], left, right)
          let row = index
          break
        endif
        let index += 1
      endwhile
      if row < 0
        let row = len(row_intervals)
        call add(row_intervals, [])
      endif
      call add(row_intervals[row], [left, right])
      let segment.row = row
    endfor
    let gap_rows[gap] = row_intervals
  endfor

  let rank_top = []
  let y = offset_y
  for rank in range(len(levels))
    call add(rank_top, y)
    let y += 3
    if rank < gap_count
      let height = max([2, len(gap_rows[rank])])
      let y += height
    endif
  endfor
  let total_height = y + 2

  let segment_rows = {}
  for gap in range(gap_count)
    let start_y = rank_top[gap] + 3
    for segment in gap_segments[gap]
      let segment.abs_row = start_y + segment.row
      let segment_rows[segment.route.edge_index . "\t" . segment.kind] = segment
    endfor
  endfor

  let total_width = max_x + 2
  let diagram = s:NewDiagram(total_width, total_height)
  let cells = diagram.cells
  let masks = diagram.masks
  let owners = diagram.owners
  let crossings = diagram.crossings

  for route in routes
    let owner = string(route.edge_index)
    let source_bottom = rank_top[route.sr] + 2
    let target_top = rank_top[route.tr]
    let source_row = source_bottom
    let target_row = target_top - 1
    let source_segment = get(segment_rows,
          \ route.edge_index . "\t" . (route.tr == route.sr + 1 ? 'adj' : 'src'), {})
    if !empty(source_segment)
      let source_row = source_segment.abs_row
    endif
    let target_segment = get(segment_rows, route.edge_index . "\tdst", {})
    if !empty(target_segment)
      let target_row = target_segment.abs_row
    endif
    call s:AddVertical(masks, owners, crossings,
          \ route.sxp, source_bottom, source_row, owner)
    if route.sxp != route.channel
      call s:AddHorizontal(masks, owners, crossings,
            \ source_row, route.sxp, route.channel, owner)
    endif
    call s:AddVertical(masks, owners, crossings,
          \ route.channel, source_row, target_row, owner)
    if route.channel != route.dxp
      call s:AddHorizontal(masks, owners, crossings,
            \ target_row, route.channel, route.dxp, owner)
    endif
    call s:AddVertical(masks, owners, crossings,
          \ route.dxp, target_row, target_top, owner)
    call s:SetArrow(masks, owners, crossings,
          \ target_top - 1, route.dxp, 'down', owner)
  endfor

  for row in range(total_height)
    for column in range(total_width)
      if masks[row][column] != 0
        let cells[row][column] = s:MaskGlyph(masks[row][column],
              \ crossings[row][column], unicode)
      endif
    endfor
  endfor

  let placed = []
  for gid in gids
    call add(placed, {'block': info[gid].block, 'top': rank_top[info[gid].rank],
          \ 'left': info[gid].left, 'width': info[gid].bw})
  endfor
  for item in placed
    let block = item.block
    let box = s:GraphvizBoxLines(block.label, item.width, chars)
    for line_offset in range(len(box))
      call s:PutText(cells, item.top + line_offset, item.left, box[line_offset])
    endfor
  endfor

  let lines = []
  let items = []
  call s:AddLine(lines, items, a:bundle.header . ': ' . a:bundle.title, {})
  if a:bundle.kind ==# 'architect'
    let error = getwinvar(a:winid, 'oberon_preview_error', '')
    if !empty(error)
      call s:AddLine(lines, items, error, {})
    endif
    call s:AddLine(lines, items,
          \ 'Enter: open  a: add connection  d: remove connection  y/n: confirm', {})
  else
    call s:AddLine(lines, items,
          \ 'Enter: open  a: add connection  d: remove connection  Backspace: back', {})
  endif
  call s:AddLine(lines, items, '', {})
  let base = len(lines)
  for item in placed
    let block = item.block
    let top = item.top
    let left = item.left
    let box_w = item.width
    let custom = get(get(a:bundle, 'node_items', {}), block.id, {})
    if !empty(custom)
      let node_item = copy(custom)
    else
      let node_item = {
            \ 'kind': block.kind, 'key': 'block:' . block.id,
            \ 'comp': block.id, 'label': block.label}
      if block.kind ==# 'module'
        let node_item.module = block.label
      endif
    endif
    let node_item.line = base + top + 1
    let node_item.col = s:ByteColumn(cells[top + 1], left)
    let node_item.end_col = node_item.col
          \ + strlen(join(cells[top + 1][left : left + box_w - 1], '')) - 1
    if !has_key(node_item, 'key')
      let node_item.key = 'block:' . block.id
    endif
    call add(items, node_item)
    call add(items, extend(copy(node_item), {'line': node_item.line + 1}))
    call add(items, extend(copy(node_item), {'line': node_item.line + 2}))
  endfor
  for row in cells
    call add(lines, substitute(join(row, ''), ' \+$', '', ''))
  endfor
  while !empty(lines) && lines[-1] =~# '^\s*$'
    call remove(lines, -1)
  endwhile
  call s:AddConnectionLines(lines, items, a:bundle.internal,
        \ a:bundle.portals, a:bundle.model, chars)
  if a:bundle.kind ==# 'architect'
    call setbufvar(winbufnr(a:winid), 'oberon_graph_edit_items',
          \ filter(copy(items), 'v:val.kind ==# "connection"'))
  else
    call setbufvar(winbufnr(a:winid), 'oberon_graph_edit_items', [])
  endif
  call s:RenderBuffer(lines, items, a:winid)
endfunction

function! s:GraphvizComplete(bundle, graph) abort
  let mapped = s:GraphvizMap(a:bundle, a:graph)
  if empty(mapped.nodes)
    return 0
  endif
  call s:GraphvizDraw(a:bundle, a:graph, mapped, a:bundle.winid)
  return 1
endfunction

function! s:GraphvizFinish(bundle, status, output) abort
  if a:status != 0
    call s:GraphvizFallback(a:bundle)
    return
  endif
  let graph = s:ParsePlain(a:output)
  if !s:GraphvizComplete(a:bundle, graph)
    call s:GraphvizFallback(a:bundle)
  endif
endfunction

function! s:GraphvizFallback(bundle) abort
  let current = win_getid()
  if a:bundle.winid != 0 && a:bundle.winid != current && s:WindowFor(a:bundle.winid)
    call win_gotoid(a:bundle.winid)
  endif
  let b:oberon_graph_fallback = 1
  if a:bundle.kind ==# 'architect'
    call s:RenderLegacyArchitecture(a:bundle)
  elseif a:bundle.kind ==# 'overview'
    call s:RenderOverview(a:bundle.model, a:bundle.winid)
  elseif a:bundle.kind ==# 'external'
    call s:RenderExternalPage(a:bundle.model, a:bundle.winid)
  elseif a:bundle.kind ==# 'cycle'
    let comp = a:bundle.model.comps[a:bundle.comp_id]
    call s:RenderCyclePage(comp, a:bundle.model, a:bundle.winid)
  else
    call s:RenderBlocks(a:bundle.title, a:bundle.blocks, a:bundle.model,
          \ get(a:bundle, 'mode', 'root'), a:bundle.winid, a:bundle.header)
  endif
  if current != win_getid() && s:Reachable(current)
    call win_gotoid(current)
  endif
endfunction

function! s:GraphvizRender(bundle) abort
  if !s:UseGraphviz()
    call s:GraphvizFallback(a:bundle)
    return
  endif
  if has_key(s:graphviz_cache, a:bundle.cache_key)
    call s:GraphvizFinish(a:bundle, 0, s:graphviz_cache[a:bundle.cache_key])
    return
  endif
  let dot = get(g:, 'oberon_graph_dot', 'dot')
  let input = tempname()
  call writefile(split(s:GraphvizDOT(a:bundle), "\n"), input)
  try
    let output = system(dot . ' -Tplain ' . shellescape(input))
  finally
    silent! call delete(input)
  endtry
  if !empty(output)
    let s:graphviz_cache[a:bundle.cache_key] = output
  endif
  call s:GraphvizFinish(a:bundle, v:shell_error, output)
endfunction

function! s:FindPreviewWindow() abort
  for info in getwininfo()
    if getbufvar(info.bufnr, 'oberon_graph_preview', 0)
      return info.winid
    endif
  endfor
  return 0
endfunction

function! oberon#graph#PreviewChanged(winid) abort
  let previewwin = s:FindPreviewWindow()
  if previewwin == 0
    return
  endif
  let saved = getwinvar(previewwin, 'oberon_preview_model', {})
  let source_buf = get(saved, 'buffer', -1)
  if a:winid != 0 && winbufnr(a:winid) != source_buf
        \ && a:winid != previewwin
    return
  endif
  call s:PreviewSchedule(previewwin)
endfunction

function! s:PreviewRefresh(winid) abort
  if a:winid == 0 || !s:WindowFor(a:winid)
    return
  endif
  let saved = getwinvar(a:winid, 'oberon_preview_model', {})
  if empty(saved)
    return
  endif
  let spec = s:PreviewSpecFromBuffer(a:winid, saved)
  call setwinvar(a:winid, 'oberon_preview_error',
        \ get(spec, 'error', ''))
  if get(spec, 'error', '') ==# ''
    call s:RenderArchitecture(spec, a:winid)
  endif
endfunction

function! s:PreviewSpecFromBuffer(winid, saved) abort
  let source_buf = get(a:saved, 'buffer', -1)
  if source_buf <= 0 || !bufloaded(source_buf)
    return {'error': 'Oberon architect: sketch buffer is not available'}
  endif
  let lines = getbufline(source_buf, 1, '$')
  return oberon#architect#ParseLines(lines)
endfunction

function! s:PreviewSourceLines(winid) abort
  let saved = getwinvar(a:winid, 'oberon_preview_model', {})
  let source_buf = get(saved, 'buffer', -1)
  if source_buf > 0 && bufloaded(source_buf)
    return getbufline(source_buf, 1, '$')
  endif
  return getbufline(winbufnr(a:winid), 1, '$')
endfunction

function! s:PreviewUpdateText(winid, spec, lines) abort
  let saved = getwinvar(a:winid, 'oberon_preview_model', {})
  let source_buf = get(saved, 'buffer', -1)
  if source_buf <= 0 || !bufloaded(source_buf)
    return
  endif
  let rendered = oberon#architect#RenderSpec(a:spec, a:lines)
  call setbufline(source_buf, 1, rendered)
  setbufvar(source_buf, '&modified', 1)
  let saved.rendered = 1
endfunction

function! s:PreviewSchedule(winid) abort
  if a:winid == 0 || !s:WindowFor(a:winid)
    return
  endif
  let delay = max([50, str2nr(string(get(g:, 'oberon_graph_debounce', 250)))])
  let existing = getwinvar(a:winid, 'oberon_preview_timer', -1)
  if existing > 0 && exists('*timer_stop')
    call timer_stop(existing)
  endif
  if exists('*timer_start')
    let timer = timer_start(delay, {-> s:PreviewRefresh(a:winid)})
    call setwinvar(a:winid, 'oberon_preview_timer', timer)
  else
    call s:PreviewRefresh(a:winid)
  endif
endfunction

function! s:PreviewSelectedConnection() abort
  let line_number = line('.')
  for item in get(b:, 'oberon_graph_items', [])
    if item.kind ==# 'connection' && item.line == line_number
      return item
    endif
  endfor
  return {}
endfunction

function! s:PreviewAddConnection() abort
  let previewwin = s:FindPreviewWindow()
  if previewwin == 0
    return
  endif
  if !s:Reachable(previewwin)
    return
  endif
  let saved = getwinvar(previewwin, 'oberon_preview_model', {})
  let spec = get(saved, 'spec', {})
  if empty(spec)
    return
  endif
  let lines = s:PreviewSourceLines(previewwin)
  let modules = sort(copy(spec.modules))
  if empty(modules)
    echo 'Oberon architect: no modules in sketch'
    return
  endif
  let default_source = modules[0]
  if win_getid() == previewwin
    let selected = s:SelectedModuleItem()
    if !empty(selected) && has_key(selected, 'label')
      let default_source = selected.label
    endif
  endif
  let source = input('Module: ', default_source)
  if empty(source)
    return
  endif
  let source = trim(source)
  if index(modules, source) < 0
    echo 'Oberon architect: unknown module ' . source
    return
  endif
  let target = input('Dependency of ' . source . ': ')
  if empty(target)
    return
  endif
  let target = trim(target)
  if target !~# '\m^[A-Za-z][A-Za-z0-9_]*$'
        \ || index(oberon#parser#Keywords(), target) >= 0
    echo 'Oberon architect: invalid module name ' . target
    return
  endif
  if target ==# source
    echo 'Oberon architect: a module cannot import itself'
    return
  endif
  for edge in spec.edges
    if edge.source ==# source && edge.target ==# target
      echo 'Oberon architect: connection already exists'
      return
    endif
  endfor
  let candidate = copy(spec)
  call add(candidate.edges, {'source': source, 'target': target})
  if index(candidate.modules, target) < 0
    call add(candidate.modules, target)
  endif
  let validated = oberon#architect#ParseLines(
        \ oberon#architect#RenderSpec(candidate, lines))
  if get(validated, 'error', '') !=# ''
    echo validated.error
    return
  endif
  call s:PreviewUpdateText(previewwin, candidate, lines)
  call setwinvar(previewwin, 'oberon_preview_model',
        \ extend(saved, {'spec': candidate}))
  call s:RenderArchitecture(candidate, previewwin)
endfunction

function! s:PreviewDeleteConnection() abort
  let previewwin = s:FindPreviewWindow()
  if previewwin == 0
    return
  endif
  let saved = getwinvar(previewwin, 'oberon_preview_model', {})
  let spec = get(saved, 'spec', {})
  if empty(spec) || empty(spec.edges)
    echo 'Oberon architect: no connections to remove'
    return
  endif
  let selected = win_getid() == previewwin ? s:PreviewSelectedConnection() : {}
  if !empty(selected)
    let source = selected.source
    let target = selected.target
  else
    let choices = map(copy(spec.edges),
          \ 'v:val.source . " --> " . v:val.target')
    let choice = inputlist(['Remove connection:'] + choices)
    if choice < 1 || choice > len(spec.edges)
      return
    endif
    let focused = spec.edges[choice - 1]
    let source = focused.source
    let target = focused.target
  endif
  let edges = []
  for edge in spec.edges
    if edge.source !=# source || edge.target !=# target
      call add(edges, edge)
    endif
  endfor
  let candidate = copy(spec)
  let candidate.edges = edges
  let lines = s:PreviewSourceLines(previewwin)
  call s:PreviewUpdateText(previewwin, candidate, lines)
  call setwinvar(previewwin, 'oberon_preview_model',
        \ extend(saved, {'spec': candidate}))
  call s:RenderArchitecture(candidate, previewwin)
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
    let item = {}
    if has_key(a:model.comps, edge.from) && has_key(a:model.comps, edge.to)
          \ && a:model.comps[edge.from].kind ==# 'module'
          \ && a:model.comps[edge.to].kind ==# 'module'
      let item = {
            \ 'kind': 'connection', 'source': edge.from_label,
            \ 'target': edge.to_label,
            \ 'key': 'connection:' . edge.from . ':' . edge.to}
      if exists('b:oberon_graph_edit_items')
        call add(b:oberon_graph_edit_items, item)
      endif
    endif
    call s:AddLine(a:lines, a:items,
          \ '  ' . edge.from_label . a:chars.arrow . edge.to_label, item)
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
  if s:UseGraphviz()
    let bundle = s:GraphvizBundle(a:title, a:header, blocks, a:model, a:winid)
    let bundle.mode = a:mode
    call s:GraphvizRender(bundle)
    return
  endif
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
  let edit_items = []
  for item in a:items
    if item.kind ==# 'connection'
      call add(edit_items, item)
    endif
  endfor
  call setbufvar(bufnr, 'oberon_graph_edit_items', edit_items)
  if current != winid && s:Reachable(current)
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
  unlet! b:oberon_graph_fallback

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
  if current != winid && s:Reachable(current)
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
  let b:oberon_graph_edit_items = []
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
  if current != winid && s:Reachable(current)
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
  if get(b:, 'oberon_graph_preview', 0)
    call s:ClosePreviewWindow(win_getid())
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
  elseif item.kind ==# 'connection'
    echo 'Oberon graph: press d to remove ' . item.source . ' -> ' . item.target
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
    if current != winid && s:Reachable(current)
      call win_gotoid(current)
    endif
    return
  endif
  let entry = remove(b:oberon_graph_history, -1)
  call s:RenderPage(entry.page, entry.key)
  if current != winid && s:Reachable(current)
    call win_gotoid(current)
  endif
endfunction
