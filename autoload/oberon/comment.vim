" Block comment toggling for Oberon source ranges.

function! s:FirstNonBlank(lines) abort
  for index in range(len(a:lines))
    if a:lines[index] !~# '\m^\s*$'
      return index
    endif
  endfor
  return -1
endfunction

function! s:LastNonBlank(lines) abort
  let index = len(a:lines) - 1
  while index >= 0
    if a:lines[index] !~# '\m^\s*$'
      return index
    endif
    let index -= 1
  endwhile
  return -1
endfunction

function! s:Scan(lines) abort
  let state = {'comments': [], 'has_code': 0, 'valid': 1, 'depth': 0}
  let comment = {}
  let line_nr = 0
  for line in a:lines
    let line_nr += 1
    let index = 0
    let length = strlen(line)
    while index < length
      if state.depth > 0
        let next_open = stridx(line, '(*', index)
        let next_close = stridx(line, '*)', index)
        if next_open < 0 && next_close < 0
          break
        elseif next_close >= 0 && (next_open < 0 || next_close < next_open)
          let state.depth -= 1
          if state.depth == 0
            let comment.end_line = line_nr
            let comment.end_col = next_close + 2
            call add(state.comments, comment)
            let comment = {}
          endif
          let index = next_close + 2
        else
          let state.depth += 1
          let index = next_open + 2
        endif
        continue
      endif

      if strpart(line, index, 2) ==# '(*'
        let state.depth = 1
        let comment = {'line': line_nr, 'col': index + 1}
        let index += 2
        continue
      endif

      let char = line[index]
      if char ==# '"'
        let state.has_code = 1
        let end_quote = stridx(line, '"', index + 1)
        if end_quote < 0
          let state.valid = 0
          break
        endif
        let index = end_quote + 1
        continue
      elseif char =~# '\m^\s$'
        let index += 1
        continue
      endif

      let state.has_code = 1
      let index += 1
    endwhile
  endfor

  if state.depth > 0
    let state.valid = 0
  endif
  return state
endfunction

function! s:IsExactComment(lines, first, last, scan) abort
  if !a:scan.valid || a:scan.has_code || len(a:scan.comments) != 1
    return 0
  endif
  let comment = a:scan.comments[0]
  if comment.line != a:first + 1 || comment.end_line != a:last + 1
    return 0
  endif
  let first_line = a:lines[a:first]
  let last_line = a:lines[a:last]
  if strpart(first_line, 0, comment.col - 1) !~# '\m^\s*$'
    return 0
  endif
  if strpart(last_line, comment.end_col) !~# '\m^\s*$'
    return 0
  endif
  return 1
endfunction

function! s:RemoveComment(lines, first, last, comment) abort
  let result = copy(a:lines)
  let open_index = a:comment.col - 1
  let close_index = a:comment.end_col - 2
  let open_end = open_index + 2
  if strpart(result[a:first], open_end, 1) ==# ' '
    let open_end += 1
  endif
  let close_start = close_index
  if close_start > 0 && strpart(result[a:last], close_start - 1, 1) ==# ' '
    let close_start -= 1
  endif

  if a:first == a:last
    let line = result[a:first]
    if close_start <= open_end
      let result[a:first] = strpart(line, 0, open_index) . strpart(line, close_index + 2)
    else
      let result[a:first] = strpart(line, 0, open_index)
            \ . strpart(line, open_end, close_start - open_end)
            \ . strpart(line, close_index + 2)
    endif
    return result
  endif

  let result[a:first] = strpart(result[a:first], 0, open_index)
        \ . strpart(result[a:first], open_end)
  let result[a:last] = strpart(result[a:last], 0, close_start)
        \ . strpart(result[a:last], close_index + 2)
  return result
endfunction

function! s:AddComment(lines, first, last) abort
  let result = copy(a:lines)
  let first_line = result[a:first]
  let lead = matchstr(first_line, '\m^\s*')
  let content = strpart(first_line, strlen(lead))
  if a:first == a:last
    let trail = matchstr(content, '\m\s*$')
    let content = strpart(content, 0, strlen(content) - strlen(trail))
    let result[a:first] = lead . '(* ' . content . ' *)' . trail
  else
    let last_line = result[a:last]
    let trail = matchstr(last_line, '\m\s*$')
    let last_content = strpart(last_line, 0, strlen(last_line) - strlen(trail))
    let result[a:first] = lead . '(* ' . content
    let result[a:last] = last_content . ' *)' . trail
  endif
  return result
endfunction

function! oberon#comment#Toggle(...) abort
  if &filetype !=# 'oberon'
    return
  endif
  let first = a:0 >= 1 ? a:1 : line('.')
  let last = a:0 >= 2 ? a:2 : first
  if first > last
    let [first, last] = [last, first]
  endif
  let first = max([1, first])
  let last = min([line('$'), last])

  let lines = getline(first, last)
  let local_first = s:FirstNonBlank(lines)
  let local_last = s:LastNonBlank(lines)
  if local_first < 0
    return
  endif

  let scan = s:Scan(lines)
  if s:IsExactComment(lines, local_first, local_last, scan)
    let updated = s:RemoveComment(lines, local_first, local_last, scan.comments[0])
  else
    let updated = s:AddComment(lines, local_first, local_last)
  endif

  call setline(first, updated)
endfunction
