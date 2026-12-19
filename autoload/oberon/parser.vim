" Lexical and declaration parser for Oberon-07 modules.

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

function! s:IsIdent(token) abort
  return a:token.text =~# '\m^[A-Za-z][A-Za-z0-9_]*$' && !has_key(s:keywords, a:token.text)
endfunction

function! s:IsBlockOpener(text) abort
  return index(['IF', 'CASE', 'WHILE', 'FOR', 'RECORD', 'PROCEDURE'], a:text) >= 0
endfunction

function! s:SkipProcedure(tokens, index) abort
  let index = a:index
  let size = len(a:tokens)
  if index < size && s:IsIdent(a:tokens[index])
    let index += 1
  endif
  if index < size && a:tokens[index].text ==# '*'
    let index += 1
  endif

  let parens = 0
  let brackets = 0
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
    elseif text ==# ';' && parens == 0 && brackets == 0
      let index += 1
      break
    elseif parens == 0 && brackets == 0 && index(['CONST', 'TYPE', 'VAR', 'BEGIN', 'END'], text) >= 0
      break
    endif
    let index += 1
  endwhile

  let depth = 0
  while index < size
    let text = a:tokens[index].text
    if s:IsBlockOpener(text)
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
      return index + 1
    elseif depth == 0 && parens == 0 && brackets == 0 &&
          \ index(['CONST', 'TYPE', 'VAR', 'BEGIN', 'END'], text) >= 0
      return index
    endif
    let index += 1
  endwhile
  return index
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
      let index += 1
      if index < size && s:IsIdent(tokens[index])
        let name = tokens[index]
        let index += 1
        let exported = 0
        if index < size && tokens[index].text ==# '*'
          let exported = 1
          let index += 1
        endif
        call add(result.declarations, {
              \ 'name': name.text, 'kind': 'PROCEDURE', 'line': name.line,
              \ 'col': name.col, 'exported': exported})
      endif
      let index = s:SkipProcedure(tokens, index)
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
