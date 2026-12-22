" Lexical and declaration parser for Oberon modules.

let s:keywords = {
      \ 'ARRAY': 1, 'BEGIN': 1, 'BY': 1, 'CASE': 1, 'CONST': 1, 'DIV': 1,
      \ 'DO': 1, 'ELSE': 1, 'ELSIF': 1, 'END': 1, 'FALSE': 1, 'FOR': 1,
      \ 'IF': 1, 'IMPORT': 1, 'IN': 1, 'IS': 1, 'MOD': 1, 'MODULE': 1,
      \ 'NIL': 1, 'OF': 1, 'OR': 1, 'POINTER': 1, 'PROCEDURE': 1,
      \ 'RECORD': 1, 'REPEAT': 1, 'RETURN': 1, 'THEN': 1, 'TO': 1,
      \ 'TRUE': 1, 'TYPE': 1, 'UNTIL': 1, 'VAR': 1, 'WHILE': 1,
      \ }

let s:token_pattern = '\m^\%([A-Za-z][A-Za-z0-9_]*\|\d[0-9A-Fa-f]*[XH]\|\d\+\.\d\+\%(E[+-]\=\d\+\)\=\|\d\+\%(E[+-]\=\d\+\)\=\|:=\|\.\.\|[[:punct:]]\)'

function! oberon#parser#Tokenize(lines) abort
  let tokens = []
  let depth = 0
  let line_nr = 0
  for line in a:lines
    let line_nr += 1
    let index = 0
    let length = strlen(line)
    while index < length
      if depth > 0
        let open = stridx(line, '(*', index)
        let close = stridx(line, '*)', index)
        if close < 0 && open < 0
          break
        elseif close >= 0 && (open < 0 || close < open)
          let depth -= 1
          let index = close + 2
        else
          let depth += 1
          let index = open + 2
        endif
        continue
      endif

      let char = line[index]
      if char =~# '[[:space:]]'
        let index += 1
        continue
      elseif char ==# '(' && strpart(line, index, 2) ==# '(*'
        let depth = 1
        let index += 2
        continue
      elseif char ==# '"'
        let end_quote = stridx(line, '"', index + 1)
        if end_quote < 0
          break
        endif
        let index = end_quote + 1
        continue
      endif

      let token = matchstr(strpart(line, index), s:token_pattern)
      if empty(token)
        let index += 1
        continue
      endif
      call add(tokens, {'text': token, 'line': line_nr, 'col': index + 1})
      let index += strlen(token)
    endwhile
  endfor
  return tokens
endfunction

function! s:IsProcedureType(tokens, index) abort
  if a:index == 0
    return 0
  endif
  return index(['=', ':', ',', 'OF', 'TO', '[', '('], a:tokens[a:index - 1].text) >= 0
endfunction

function! s:IsIdent(token) abort
  return a:token.text =~# '\m^[A-Za-z][A-Za-z0-9_]*$' && !has_key(s:keywords, a:token.text)
endfunction

function! s:IsBlockOpener(text) abort
  return index(['IF', 'CASE', 'WHILE', 'FOR', 'LOOP', 'WITH', 'RECORD'], a:text) >= 0
endfunction

function! s:SkipParenGroup(tokens, index) abort
  let index = a:index
  let size = len(a:tokens)
  let depth = 0
  while index < size
    let text = a:tokens[index].text
    if text ==# '('
      let depth += 1
    elseif text ==# ')'
      let depth -= 1
      if depth == 0
        return index + 1
      endif
    endif
    let index += 1
  endwhile
  return index
endfunction

function! s:FormatType(tokens) abort
  let text = ''
  for token in a:tokens
    if empty(text)
      let text = token.text
    elseif token.text =~# '\m^[.,\])]$' || text =~# '\m[.(\[]$'
      let text .= token.text
    else
      let text .= ' ' . token.text
    endif
  endfor
  return text
endfunction

function! s:ParseFormalParameters(tokens, index) abort
  let params = []
  let index = a:index + 1
  let size = len(a:tokens)
  while index < size
    if a:tokens[index].text ==# ')'
      return [params, index + 1]
    endif

    let mode = 0
    if a:tokens[index].text ==# 'VAR'
      let mode = 1
      let index += 1
    endif

    let names = []
    while index < size && s:IsIdent(a:tokens[index])
      call add(names, a:tokens[index])
      let index += 1
      if index < size && a:tokens[index].text ==# ','
        let index += 1
        continue
      endif
      break
    endwhile

    if empty(names)
      let index += 1
      continue
    endif

    if index < size && a:tokens[index].text ==# ':'
      let index += 1
    else
      continue
    endif

    let type_start = index
    let parens = 0
    let brackets = 0
    let blocks = 0
    while index < size
      let text = a:tokens[index].text
      if text ==# '('
        let parens += 1
      elseif text ==# ')' && parens > 0
        let parens -= 1
      elseif text ==# '['
        let brackets += 1
      elseif text ==# ']' && brackets > 0
        let brackets -= 1
      elseif text ==# 'RECORD' || text ==# 'CASE'
        let blocks += 1
      elseif text ==# 'END' && blocks > 0
        let blocks -= 1
      elseif parens == 0 && brackets == 0 && blocks == 0 &&
            \ (text ==# ';' || text ==# ')')
        break
      endif
      let index += 1
    endwhile

    let type = s:FormatType(a:tokens[type_start : index - 1])
    for name in names
      call add(params, {
            \ 'name': name.text, 'mode': mode, 'type': type,
            \ 'line': name.line, 'col': name.col})
    endfor

    if index < size && a:tokens[index].text ==# ';'
      let index += 1
    elseif index < size && a:tokens[index].text ==# ')'
      return [params, index + 1]
    endif
  endwhile
  return [params, index]
endfunction

function! s:SkipProcedureBody(tokens, index) abort
  let index = a:index
  let size = len(a:tokens)
  let depth = 0
  while index < size
    let text = a:tokens[index].text
    if text ==# 'PROCEDURE' && !s:IsProcedureType(a:tokens, index)
      let depth += 1
    elseif s:IsBlockOpener(text)
      let depth += 1
    elseif text ==# 'END'
      if depth == 0
        let index += 1
        if index < size && s:IsIdent(a:tokens[index])
          let index += 1
        endif
        if index < size && a:tokens[index].text ==# ';'
          return index + 1
        endif
        return index
      endif
      let depth -= 1
    endif
    let index += 1
  endwhile
  return index
endfunction

function! s:ParseProcedure(tokens, index) abort
  let size = len(a:tokens)
  let index = a:index + 1

  if index < size && a:tokens[index].text ==# '('
    let index = s:SkipParenGroup(a:tokens, index)
  endif
  if !(index < size && s:IsIdent(a:tokens[index]))
    return [{}, index]
  endif

  let name = a:tokens[index]
  let index += 1
  let exported = 0
  if index < size && a:tokens[index].text ==# '*'
    let exported = 1
    let index += 1
  endif

  let params = []
  if index < size && a:tokens[index].text ==# '('
    let [params, index] = s:ParseFormalParameters(a:tokens, index)
  endif

  if index < size && a:tokens[index].text ==# ':'
    let index += 1
    let parens = 0
    let brackets = 0
    let blocks = 0
    while index < size
      let text = a:tokens[index].text
      if text ==# '('
        let parens += 1
      elseif text ==# ')' && parens > 0
        let parens -= 1
      elseif text ==# '['
        let brackets += 1
      elseif text ==# ']' && brackets > 0
        let brackets -= 1
      elseif (text ==# 'RECORD' || text ==# 'CASE') && parens == 0 && brackets == 0
        let blocks += 1
      elseif text ==# 'END' && blocks > 0 && parens == 0 && brackets == 0
        let blocks -= 1
      elseif parens == 0 && brackets == 0 && text ==# ';'
        if blocks > 0
          let index += 1
          continue
        endif
        break
      endif
      let index += 1
    endwhile
  endif

  if index < size && a:tokens[index].text ==# ';'
    let index += 1
  endif

  let declaration = {
        \ 'name': name.text, 'kind': 'PROCEDURE', 'line': name.line,
        \ 'col': name.col, 'exported': exported, 'params': params}
  return [declaration, s:SkipProcedureBody(a:tokens, index)]
endfunction

function! s:SkipDeclaration(tokens, index) abort
  let index = a:index
  let depth = 0
  let parens = 0
  let brackets = 0
  let size = len(a:tokens)
  while index < size
    let text = a:tokens[index].text
    if text ==# 'RECORD' || text ==# 'CASE'
      let depth += 1
    elseif text ==# 'END'
      if depth == 0
        return index
      endif
      let depth -= 1
    elseif text ==# '('
      let parens += 1
    elseif text ==# ')' && parens > 0
      let parens -= 1
    elseif text ==# '['
      let brackets += 1
    elseif text ==# ']' && brackets > 0
      let brackets -= 1
    elseif text ==# ';' && depth == 0 && parens == 0 && brackets == 0
      let index += 1
      return index
    elseif depth == 0 && parens == 0 && brackets == 0 &&
          \ index(['CONST', 'TYPE', 'VAR', 'BEGIN', 'END'], text) >= 0
      return index
    endif
    let index += 1
  endwhile
  return index
endfunction

function! s:ReadNameList(tokens, index) abort
  let names = []
  let index = a:index
  let size = len(a:tokens)
  while index < size && s:IsIdent(a:tokens[index])
    let exported = 0
    let name = a:tokens[index]
    let index += 1
    if index < size && a:tokens[index].text ==# '*'
      let exported = 1
      let index += 1
    endif
    call add(names, {'name': name.text, 'line': name.line, 'col': name.col, 'exported': exported})
    if index < size && a:tokens[index].text ==# ','
      let index += 1
      continue
    endif
    break
  endwhile
  return [names, index]
endfunction

function! s:ParseImports(tokens, index) abort
  let imports = []
  let index = a:index
  let size = len(a:tokens)
  while index < size
    let token = a:tokens[index]
    if !s:IsIdent(token)
      break
    endif
    let local = token.text
    let module = token.text
    let index += 1
    if index < size && a:tokens[index].text ==# ':='
      let index += 1
      if index < size && s:IsIdent(a:tokens[index])
        let module = a:tokens[index].text
        let index += 1
      endif
    endif
    call add(imports, {'name': local, 'module': module, 'line': token.line})
    if index < size && a:tokens[index].text ==# ','
      let index += 1
      continue
    endif
    break
  endwhile
  return [imports, index]
endfunction

function! oberon#parser#Parse(lines) abort
  let tokens = oberon#parser#Tokenize(a:lines)
  let result = {'module': '', 'imports': [], 'declarations': []}
  let size = len(tokens)
  let index = 0
  let section = ''

  while index < size
    let text = tokens[index].text
    if text ==# 'MODULE'
      if index + 1 < size && s:IsIdent(tokens[index + 1])
        let result.module = tokens[index + 1].text
      endif
      let index += 2
      if index < size && tokens[index].text ==# ';'
        let index += 1
      endif
      continue
    elseif text ==# 'IMPORT'
      let [imports, index] = s:ParseImports(tokens, index + 1)
      call extend(result.imports, imports)
      if index < size && tokens[index].text ==# ';'
        let index += 1
      endif
      continue
    elseif text ==# 'CONST' || text ==# 'TYPE' || text ==# 'VAR'
      let section = text
      let index += 1
      continue
    elseif text ==# 'PROCEDURE'
      let [declaration, index] = s:ParseProcedure(tokens, index)
      if !empty(declaration)
        call add(result.declarations, declaration)
      endif
      let section = ''
      continue
    elseif text ==# 'BEGIN' || text ==# 'END'
      let section = ''
      let index += 1
      continue
    endif

    if empty(section)
      let index += 1
      continue
    endif

    let [names, next] = s:ReadNameList(tokens, index)
    if !empty(names) && next < size
      let delimiter = tokens[next].text
      if (section ==# 'CONST' && delimiter ==# '=') ||
            \ (section ==# 'TYPE' && delimiter ==# '=') ||
            \ (section ==# 'VAR' && delimiter ==# ':')
        for name in names
          call add(result.declarations, {
                \ 'name': name.name, 'kind': section, 'line': name.line,
                \ 'col': name.col, 'exported': name.exported})
        endfor
        let index = s:SkipDeclaration(tokens, next + 1)
        continue
      endif
    endif

    let index = next > index ? next : index + 1
  endwhile

  return result
endfunction

function! oberon#parser#Keywords() abort
  return sort(keys(s:keywords))
endfunction
