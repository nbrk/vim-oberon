" Oberon-07/Oberon-2 module formatter.

let s:keywords = {
      \ 'ARRAY': 1, 'BEGIN': 1, 'BY': 1, 'CASE': 1, 'CONST': 1, 'DIV': 1,
      \ 'DO': 1, 'ELSE': 1, 'ELSIF': 1, 'END': 1, 'EXIT': 1, 'FALSE': 1,
      \ 'FOR': 1, 'IF': 1, 'IMPORT': 1, 'IN': 1, 'IS': 1, 'LOOP': 1,
      \ 'MOD': 1, 'MODULE': 1, 'NIL': 1, 'OF': 1, 'OR': 1, 'POINTER': 1,
      \ 'PROCEDURE': 1, 'RECORD': 1, 'REPEAT': 1, 'RETURN': 1, 'THEN': 1,
      \ 'TO': 1, 'TRUE': 1, 'TYPE': 1, 'UNTIL': 1, 'VAR': 1, 'WHILE': 1,
      \ 'WITH': 1, 'ABSTRACT': 1, 'EXTENSIBLE': 1, 'LIMITED': 1, 'EXPORT': 1,
      \ }

let s:two_char_symbols = [':=', '..', '<=', '>=', '<>']
let s:modifiers = ['ABSTRACT', 'EXTENSIBLE', 'LIMITED']

function! s:Error(line, col, message) abort
  return {'ok': 0, 'error': {'line': a:line, 'col': a:col, 'message': a:message}}
endfunction

function! s:Tokenize(lines) abort
  let source = join(a:lines, "\n")
  let tokens = []
  let comments = []
  let pos = 0
  let line = 1
  let line_start = 0
  let length = strlen(source)

  while pos < length
    let char = strpart(source, pos, 1)
    if char ==# "\n"
      let line += 1
      let line_start = pos + 1
      let pos += 1
      continue
    elseif char =~# '[[:space:]]'
      let pos += 1
      continue
    elseif strpart(source, pos, 2) ==# '(*'
      let start = pos
      let start_line = line
      let start_col = pos - line_start + 1
      let start_line_start = start - start_col + 1
      let depth = 1
      let pos += 2
      let closed = 0
      while pos < length
        if strpart(source, pos, 2) ==# '(*'
          let depth += 1
          let pos += 2
        elseif strpart(source, pos, 2) ==# '*)'
          let depth -= 1
          let pos += 2
          if depth == 0
            let closed = 1
            break
          endif
        elseif strpart(source, pos, 1) ==# "\n"
          let line += 1
          let line_start = pos + 1
          let pos += 1
        else
          let pos += 1
        endif
      endwhile
      if !closed
        return s:Error(start_line, start_col, 'unterminated comment')
      endif
      let end_col = pos - line_start + 1
      let inline_before = 0
      if !empty(tokens)
        let prev = tokens[-1]
        let inline_before = stridx(strpart(source, prev.end_pos, start - prev.end_pos), "\n") < 0
      endif
      let rest_end = stridx(source, "\n", pos)
      if rest_end < 0
        let rest_end = length
      endif
      let inline_after = strpart(source, pos, rest_end - pos) =~# '\m\S'
      call add(comments, {
            \ 'before': len(tokens),
            \ 'text': strpart(source, start, pos - start),
            \ 'line': start_line,
            \ 'col': start_col,
            \ 'end_line': line,
            \ 'end_col': end_col,
            \ 'start_pos': start,
            \ 'end_pos': pos,
            \ 'prefix': strpart(source, start_line_start, start - start_line_start),
            \ 'suffix': strpart(source, pos, rest_end - pos),
            \ 'inline_before': inline_before,
            \ 'inline_after': inline_after,
            \ 'before_space': ' ',
            \ 'after_space': ' ',
            \ 'own_line': !inline_before && !inline_after})
      continue
    elseif char ==# '"' || char ==# "'"
      let quote = char
      let start = pos
      let start_line = line
      let start_col = pos - line_start + 1
      let pos += 1
      let closed = 0
      while pos < length
        let current = strpart(source, pos, 1)
        if current ==# "\n"
          break
        elseif current ==# quote
          let pos += 1
          let closed = 1
          break
        endif
        let pos += 1
      endwhile
      if !closed
        return s:Error(start_line, start_col, 'unterminated string literal')
      endif
      call add(tokens, {
            \ 'type': 'string', 'text': strpart(source, start, pos - start),
            \ 'line': start_line, 'col': start_col,
            \ 'start_pos': start, 'end_pos': pos})
      continue
    elseif char =~# '[A-Za-z]'
      let start = pos
      let pos += 1
      while pos < length && strpart(source, pos, 1) =~# '[A-Za-z0-9_]'
        let pos += 1
      endwhile
      call add(tokens, {
            \ 'type': 'word', 'text': strpart(source, start, pos - start),
            \ 'line': line, 'col': start - line_start + 1,
            \ 'start_pos': start, 'end_pos': pos})
      continue
    elseif char =~# '[0-9]'
      let start = pos
      let rest = strpart(source, pos)
      let text = matchstr(rest, '\m^0[0-9A-Fa-f]*[XH]')
      if empty(text)
        let text = matchstr(rest, '\m^\d\+\.\d\+\%(E[+-]\=\d\+\)\=')
      endif
      if empty(text)
        let text = matchstr(rest, '\m^\d\+\%(E[+-]\=\d\+\)\=')
      endif
      if empty(text)
        let text = char
      endif
      if empty(text)
        let text = char
      endif
      let pos += strlen(text)
      call add(tokens, {
            \ 'type': 'number', 'text': text,
            \ 'line': line, 'col': start - line_start + 1,
            \ 'start_pos': start, 'end_pos': pos})
      continue
    endif

    let two = strpart(source, pos, 2)
    let start = pos
    if index(s:two_char_symbols, two) >= 0
      let text = two
      let pos += 2
    else
      let text = char
      let pos += 1
    endif
    call add(tokens, {
          \ 'type': 'symbol', 'text': text,
          \ 'line': line, 'col': start - line_start + 1,
          \ 'start_pos': start, 'end_pos': pos})
  endwhile

  for index in range(len(tokens))
    let tokens[index].idx = index
  endfor
  for comment in comments
    if comment.before > 0
      let prev = tokens[comment.before - 1]
      if comment.line == prev.line
        let gap = strpart(source, prev.end_pos, comment.start_pos - prev.end_pos)
        if gap =~# '\m^\s*$'
          let comment.before_space = gap
        endif
      endif
    endif
    if comment.before < len(tokens)
      let next = tokens[comment.before]
      if comment.end_line == next.line
        let gap = strpart(source, comment.end_pos, next.start_pos - comment.end_pos)
        if gap =~# '\m^\s*$'
          let comment.after_space = gap
        endif
      endif
    endif
  endfor
  return {'ok': 1, 'tokens': tokens, 'comments': comments}
endfunction

function! s:NewParser(lexed) abort
  return {'tokens': a:lexed.tokens, 'comments': a:lexed.comments, 'pos': 0, 'error': {}}
endfunction

function! s:EofToken(p) abort
  let line = empty(a:p.tokens) ? 1 : a:p.tokens[-1].line
  return {'type': 'eof', 'text': '', 'line': line, 'col': 1}
endfunction

function! s:Peek(p, ...) abort
  let offset = a:0 ? a:1 : 0
  let index = a:p.pos + offset
  if index >= 0 && index < len(a:p.tokens)
    return a:p.tokens[index]
  endif
  return s:EofToken(a:p)
endfunction

function! s:At(p, text) abort
  return s:Peek(a:p).text ==# a:text
endfunction

function! s:AtWord(p, text) abort
  let token = s:Peek(a:p)
  return token.type ==# 'word' && token.text ==# a:text
endfunction

function! s:Fail(p, message, token) abort
  if empty(a:p.error)
    let a:p.error = {
          \ 'line': a:token.line, 'col': a:token.col,
          \ 'message': a:message}
  endif
  return {}
endfunction

function! s:Take(p) abort
  let token = s:Peek(a:p)
  if token.type ==# 'eof'
    call s:Fail(a:p, 'unexpected end of file', token)
    return token
  endif
  let a:p.pos += 1
  return token
endfunction

function! s:Accept(p, text) abort
  if s:At(a:p, a:text)
    return s:Take(a:p)
  endif
  return {}
endfunction

function! s:Expect(p, text) abort
  let token = s:Peek(a:p)
  if token.text !=# a:text
    let found = token.type ==# 'eof' ? 'end of file' : "'" . token.text . "'"
    return s:Fail(a:p, "expected '" . a:text . "', found " . found, token)
  endif
  return s:Take(a:p)
endfunction

function! s:ExpectWord(p, text) abort
  let token = s:Peek(a:p)
  if token.type !=# 'word' || token.text !=# a:text
    let found = token.type ==# 'eof' ? 'end of file' : "'" . token.text . "'"
    return s:Fail(a:p, "expected '" . a:text . "', found " . found, token)
  endif
  return s:Take(a:p)
endfunction

function! s:IsIdentToken(token) abort
  return a:token.type ==# 'word' && !has_key(s:keywords, a:token.text)
endfunction

function! s:ExpectIdent(p) abort
  let token = s:Peek(a:p)
  if !s:IsIdentToken(token)
    let found = token.type ==# 'eof' ? 'end of file' : "'" . token.text . "'"
    return s:Fail(a:p, 'expected identifier, found ' . found, token)
  endif
  return s:Take(a:p)
endfunction

function! s:Node(kind, token) abort
  if empty(a:token) || !has_key(a:token, 'line')
    return {'kind': a:kind, 'line': 1, 'col': 1, 'start_idx': -1, 'end_idx': -1, 'end_line': 1}
  endif
  return {
        \ 'kind': a:kind, 'line': a:token.line, 'col': a:token.col,
        \ 'start_idx': get(a:token, 'idx', -1),
        \ 'end_idx': get(a:token, 'idx', -1),
        \ 'end_line': a:token.line}
endfunction

function! s:EndNode(node, token) abort
  if !empty(a:token) && has_key(a:token, 'idx')
    let a:node.end_idx = a:token.idx
  endif
  if !empty(a:token) && has_key(a:token, 'line')
    let a:node.end_line = a:token.line
  endif
  return a:node
endfunction

function! s:IsRelation(p) abort
  let token = s:Peek(a:p)
  return index(['=', '#', '<', '<=', '>', '>=', '<>'], token.text) >= 0 ||
        \ (token.type ==# 'word' && (token.text ==# 'IN' || token.text ==# 'IS'))
endfunction

function! s:IsAddOperator(p) abort
  let token = s:Peek(a:p)
  return index(['+', '-'], token.text) >= 0 ||
        \ (token.type ==# 'word' && token.text ==# 'OR')
endfunction

function! s:IsMulOperator(p) abort
  let token = s:Peek(a:p)
  return index(['*', '/', '&'], token.text) >= 0 ||
        \ (token.type ==# 'word' && (token.text ==# 'DIV' || token.text ==# 'MOD'))
endfunction

function! s:ParseQualident(p) abort
  let first = s:ExpectIdent(a:p)
  let rest = []
  while empty(a:p.error) && s:At(a:p, '.')
    let dot = s:Take(a:p)
    let name = s:ExpectIdent(a:p)
    call add(rest, {'dot': dot, 'name': name})
  endwhile
  let node = s:Node('qualident', first)
  let node.first = first
  let node.rest = rest
  return s:EndNode(node, empty(rest) ? first : rest[-1].name)
endfunction

function! s:ParseIdentDef(p) abort
  let name = s:ExpectIdent(a:p)
  let mark = s:Accept(a:p, '*')
  if empty(mark)
    let mark = s:Accept(a:p, '-')
  endif
  let node = s:Node('identdef', name)
  let node.name = name
  let node.mark = mark
  return s:EndNode(node, empty(mark) ? name : mark)
endfunction

function! s:ParsePlainIdentList(p) abort
  let items = [s:ExpectIdent(a:p)]
  let seps = []
  while empty(a:p.error) && s:At(a:p, ',')
    call add(seps, s:Take(a:p))
    call add(items, s:ExpectIdent(a:p))
  endwhile
  return {'items': items, 'seps': seps}
endfunction

function! s:ParseIdentDefList(p) abort
  let items = [s:ParseIdentDef(a:p)]
  let seps = []
  while empty(a:p.error) && s:At(a:p, ',')
    call add(seps, s:Take(a:p))
    call add(items, s:ParseIdentDef(a:p))
  endwhile
  return {'items': items, 'seps': seps}
endfunction

function! s:ParseConstDecl(p) abort
  let name = s:ParseIdentDef(a:p)
  let eq = s:Expect(a:p, '=')
  let expr = s:ParseExpression(a:p)
  let node = s:Node('const_decl', name.name)
  let node.name = name
  let node.eq = eq
  let node.expr = expr
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseTypeDecl(p) abort
  let name = s:ParseIdentDef(a:p)
  let eq = s:Expect(a:p, '=')
  let type = s:ParseType(a:p)
  let node = s:Node('type_decl', name.name)
  let node.name = name
  let node.eq = eq
  let node.type = type
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseVarDecl(p) abort
  let names = s:ParseIdentDefList(a:p)
  let colon = s:Expect(a:p, ':')
  let type = s:ParseType(a:p)
  let node = s:Node('var_decl', names.items[0].name)
  let node.names = names
  let node.colon = colon
  let node.type = type
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseType(p) abort
  let modifiers = []
  while empty(a:p.error) && s:Peek(a:p).type ==# 'word' &&
        \ index(s:modifiers, s:Peek(a:p).text) >= 0
    call add(modifiers, s:Take(a:p))
  endwhile

  if s:AtWord(a:p, 'ARRAY')
    let kw = s:Take(a:p)
    let lengths = []
    let seps = []
    if !s:AtWord(a:p, 'OF')
      while empty(a:p.error)
        call add(lengths, s:ParseExpression(a:p))
        if s:At(a:p, ',')
          call add(seps, s:Take(a:p))
          continue
        endif
        break
      endwhile
    endif
    let of_tok = s:ExpectWord(a:p, 'OF')
    let element = s:ParseType(a:p)
    let node = s:Node('array_type', kw)
    let node.modifiers = modifiers
    let node.kw = kw
    let node.lengths = lengths
    let node.seps = seps
    let node.of_tok = of_tok
    let node.element = element
    return s:EndNode(node, s:Peek(a:p, -1))
  endif

  if s:AtWord(a:p, 'RECORD')
    let kw = s:Take(a:p)
    while empty(a:p.error) && s:Peek(a:p).type ==# 'word' &&
          \ index(s:modifiers, s:Peek(a:p).text) >= 0
      call add(modifiers, s:Take(a:p))
    endwhile
    let base = {}
    if s:At(a:p, '(')
      let open = s:Take(a:p)
      let name = s:ParseQualident(a:p)
      let close = s:Expect(a:p, ')')
      let base = {'open': open, 'name': name, 'close': close}
    endif
    let fields = []
    let variant = {}
    while empty(a:p.error)
      if s:AtWord(a:p, 'END')
        break
      elseif s:AtWord(a:p, 'CASE')
        let variant = s:ParseRecordVariant(a:p)
        break
      elseif s:At(a:p, ';')
        let semi = s:Take(a:p)
        if !empty(fields) && !has_key(fields[-1], 'semi')
          let fields[-1].semi = semi
        endif
        continue
      endif
      let field = s:ParseRecordField(a:p)
      if s:At(a:p, ';')
        let field.semi = s:Take(a:p)
      endif
      call add(fields, field)
    endwhile
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('record_type', kw)
    let node.modifiers = modifiers
    let node.kw = kw
    let node.base = base
    let node.fields = fields
    let node.variant = variant
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'POINTER')
    let kw = s:Take(a:p)
    let to_tok = s:ExpectWord(a:p, 'TO')
    let target = s:ParseType(a:p)
    let node = s:Node('pointer_type', kw)
    let node.modifiers = modifiers
    let node.kw = kw
    let node.to_tok = to_tok
    let node.target = target
    return s:EndNode(node, s:Peek(a:p, -1))
  endif

  if s:AtWord(a:p, 'PROCEDURE')
    let kw = s:Take(a:p)
    let params = {}
    if s:At(a:p, '(')
      let params = s:ParseFormalParameters(a:p)
    endif
    let return_type = {}
    if s:At(a:p, ':')
      let colon = s:Take(a:p)
      let return_type = {'colon': colon, 'type': s:ParseType(a:p)}
    endif
    let node = s:Node('proc_type', kw)
    let node.modifiers = modifiers
    let node.kw = kw
    let node.params = params
    let node.return_type = return_type
    return s:EndNode(node, s:Peek(a:p, -1))
  endif

  let name = s:ParseQualident(a:p)
  let node = s:Node('qualident_type', name.first)
  let node.modifiers = modifiers
  let node.name = name
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseRecordField(p) abort
  let names = s:ParseIdentDefList(a:p)
  let colon = s:Expect(a:p, ':')
  let type = s:ParseType(a:p)
  let node = s:Node('record_field', names.items[0])
  let node.names = names
  let node.colon = colon
  let node.type = type
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseRecordFieldList(p) abort
  let fields = []
  while empty(a:p.error)
    let token = s:Peek(a:p)
    if token.type ==# 'eof' || token.text ==# '|' || token.text ==# 'END' ||
          \ token.text ==# 'ELSE' || token.text ==# 'CASE'
      break
    elseif token.text ==# ';'
      let semi = s:Take(a:p)
      if !empty(fields) && !has_key(fields[-1], 'semi')
        let fields[-1].semi = semi
      endif
      continue
    endif
    let field = s:ParseRecordField(a:p)
    if s:At(a:p, ';')
      let field.semi = s:Take(a:p)
    endif
    call add(fields, field)
  endwhile
  return fields
endfunction

function! s:ParseRecordVariant(p) abort
  let case_kw = s:ExpectWord(a:p, 'CASE')
  let tag_name = {}
  let tag_colon = {}
  if s:IsIdentToken(s:Peek(a:p)) && s:Peek(a:p, 1).text ==# ':'
    let tag_name = s:Take(a:p)
    let tag_colon = s:Expect(a:p, ':')
  endif
  let tag_type = s:ParseQualident(a:p)
  let of_tok = s:ExpectWord(a:p, 'OF')
  let variants = []
  while empty(a:p.error)
    let labels = []
    let label_seps = []
    while empty(a:p.error)
      call add(labels, s:ParseCaseLabel(a:p))
      if s:At(a:p, ',')
        call add(label_seps, s:Take(a:p))
        continue
      endif
      break
    endwhile
    let colon = s:Expect(a:p, ':')
    let fields = s:ParseRecordFieldList(a:p)
    let variant = {
          \ 'labels': labels, 'label_seps': label_seps,
          \ 'colon': colon, 'fields': fields}
    if s:At(a:p, '|')
      let variant.pipe = s:Take(a:p)
      call add(variants, variant)
      continue
    endif
    call add(variants, variant)
    break
  endwhile
  let else_part = {}
  if s:AtWord(a:p, 'ELSE')
    let else_kw = s:Take(a:p)
    let else_part = {'kw': else_kw, 'fields': s:ParseRecordFieldList(a:p)}
  endif
  let end_tok = s:ExpectWord(a:p, 'END')
  let node = s:Node('record_variant', case_kw)
  let node.case_kw = case_kw
  let node.tag_name = tag_name
  let node.tag_colon = tag_colon
  let node.tag_type = tag_type
  let node.of_tok = of_tok
  let node.variants = variants
  let node.else_part = else_part
  let node.end_tok = end_tok
  return s:EndNode(node, end_tok)
endfunction

function! s:ParseFormalParameters(p) abort
  let open = s:Expect(a:p, '(')
  let sections = []
  if !s:At(a:p, ')')
    while empty(a:p.error)
      let var_tok = {}
      if s:AtWord(a:p, 'VAR')
        let var_tok = s:Take(a:p)
      endif
      let names = s:ParsePlainIdentList(a:p)
      let colon = s:Expect(a:p, ':')
      let type = s:ParseType(a:p)
      let section = {
            \ 'var_tok': var_tok, 'names': names, 'colon': colon,
            \ 'type': type, 'semi': {}}
      if s:At(a:p, ';')
        let section.semi = s:Take(a:p)
        call add(sections, section)
        continue
      endif
      call add(sections, section)
      break
    endwhile
  endif
  let close = s:Expect(a:p, ')')
  let return_type = {}
  if s:At(a:p, ':')
    let colon = s:Take(a:p)
    let return_type = {'colon': colon, 'type': s:ParseType(a:p)}
  endif
  return {
        \ 'kind': 'formal_parameters', 'open': open, 'sections': sections,
        \ 'close': close, 'return_type': return_type}
endfunction

function! s:ParseDesignator(p) abort
  let first = s:ExpectIdent(a:p)
  let items = []
  while empty(a:p.error)
    if s:At(a:p, '.')
      let dot = s:Take(a:p)
      call add(items, {'kind': 'select', 'dot': dot, 'name': s:ExpectIdent(a:p)})
    elseif s:At(a:p, '[')
      let open = s:Take(a:p)
      let indices = [s:ParseExpression(a:p)]
      let commas = []
      while empty(a:p.error) && s:At(a:p, ',')
        call add(commas, s:Take(a:p))
        call add(indices, s:ParseExpression(a:p))
      endwhile
      let close = s:Expect(a:p, ']')
      call add(items, {
            \ 'kind': 'index', 'open': open, 'indices': indices,
            \ 'commas': commas, 'close': close})
    elseif s:At(a:p, '^')
      call add(items, {'kind': 'deref', 'token': s:Take(a:p)})
    elseif s:At(a:p, '(')
      let open = s:Take(a:p)
      let args = []
      let commas = []
      if !s:At(a:p, ')')
        call add(args, s:ParseExpression(a:p))
        while empty(a:p.error) && s:At(a:p, ',')
          call add(commas, s:Take(a:p))
          call add(args, s:ParseExpression(a:p))
        endwhile
      endif
      let close = s:Expect(a:p, ')')
      call add(items, {
            \ 'kind': 'call', 'open': open, 'args': args,
            \ 'commas': commas, 'close': close})
    else
      break
    endif
  endwhile
  let node = s:Node('designator', first)
  let node.first = first
  let node.items = items
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseFactor(p) abort
  let token = s:Peek(a:p)
  if s:AtWord(a:p, 'NOT')
    let kw = s:Take(a:p)
    let node = s:Node('unary', kw)
    let node.op = kw
    let node.expr = s:ParseFactor(a:p)
    return s:EndNode(node, s:Peek(a:p, -1))
  endif
  if s:At(a:p, '~')
    let op = s:Take(a:p)
    let node = s:Node('unary', op)
    let node.op = op
    let node.expr = s:ParseFactor(a:p)
    return s:EndNode(node, s:Peek(a:p, -1))
  endif
  if s:At(a:p, '(')
    let open = s:Take(a:p)
    let expr = s:ParseExpression(a:p)
    let close = s:Expect(a:p, ')')
    let node = s:Node('paren', open)
    let node.open = open
    let node.expr = expr
    let node.close = close
    return s:EndNode(node, close)
  endif
  if token.type ==# 'number' || token.type ==# 'string' ||
        \ s:AtWord(a:p, 'TRUE') || s:AtWord(a:p, 'FALSE') ||
        \ s:AtWord(a:p, 'NIL')
    let atom = s:Take(a:p)
    let node = s:Node('atom', atom)
    let node.token = atom
    return s:EndNode(node, atom)
  endif
  if s:At(a:p, '{')
    let open = s:Take(a:p)
    let elements = []
    let commas = []
    if !s:At(a:p, '}')
      call add(elements, s:ParseSetElement(a:p))
      while empty(a:p.error) && s:At(a:p, ',')
        call add(commas, s:Take(a:p))
        call add(elements, s:ParseSetElement(a:p))
      endwhile
    endif
    let close = s:Expect(a:p, '}')
    let node = s:Node('set', open)
    let node.open = open
    let node.elements = elements
    let node.commas = commas
    let node.close = close
    return s:EndNode(node, close)
  endif
  if s:IsIdentToken(token)
    let designator = s:ParseDesignator(a:p)
    if s:At(a:p, '{')
      let open = s:Take(a:p)
      let elements = []
      let commas = []
      if !s:At(a:p, '}')
        call add(elements, s:ParseSetElement(a:p))
        while empty(a:p.error) && s:At(a:p, ',')
          call add(commas, s:Take(a:p))
          call add(elements, s:ParseSetElement(a:p))
        endwhile
      endif
      let close = s:Expect(a:p, '}')
      let node = s:Node('set_of', designator.first)
      let node.designator = designator
      let node.open = open
      let node.elements = elements
      let node.commas = commas
      let node.close = close
      return s:EndNode(node, close)
    endif
    return designator
  endif
  call s:Fail(a:p, "expected expression, found '" . token.text . "'", token)
  return {}
endfunction

function! s:ParseSetElement(p) abort
  let first = s:ParseExpression(a:p)
  if s:At(a:p, '..')
    let dots = s:Take(a:p)
    let last = s:ParseExpression(a:p)
    let node = s:Node('range', {'line': first.line, 'col': first.col, 'idx': first.start_idx})
    let node.first = first
    let node.dots = dots
    let node.last = last
    return s:EndNode(node, s:Peek(a:p, -1))
  endif
  return first
endfunction

function! s:ParseTerm(p) abort
  let factors = [s:ParseFactor(a:p)]
  let operators = []
  while empty(a:p.error) && s:IsMulOperator(a:p)
    call add(operators, s:Take(a:p))
    call add(factors, s:ParseFactor(a:p))
  endwhile
  if len(factors) == 1
    return factors[0]
  endif
  let node = s:Node('binary', {'line': factors[0].line, 'col': factors[0].col, 'idx': factors[0].start_idx})
  let node.factors = factors
  let node.operators = operators
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseSimpleExpression(p) abort
  let sign = {}
  if s:At(a:p, '+') || s:At(a:p, '-')
    let sign = s:Take(a:p)
  endif
  let first = s:ParseTerm(a:p)
  let terms = [first]
  let operators = []
  while empty(a:p.error) && s:IsAddOperator(a:p)
    call add(operators, s:Take(a:p))
    call add(terms, s:ParseTerm(a:p))
  endwhile
  if empty(sign) && len(terms) == 1
    return first
  endif
  let node = s:Node('additive', empty(sign) ? {'line': first.line, 'col': first.col, 'idx': first.start_idx} : sign)
  let node.sign = sign
  let node.terms = terms
  let node.operators = operators
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseExpression(p) abort
  let first = s:ParseSimpleExpression(a:p)
  if empty(a:p.error) && s:IsRelation(a:p)
    let op = s:Take(a:p)
    let second = s:ParseSimpleExpression(a:p)
    let node = s:Node('relation', {'line': first.line, 'col': first.col, 'idx': first.start_idx})
    let node.left = first
    let node.op = op
    let node.right = second
    return s:EndNode(node, s:Peek(a:p, -1))
  endif
  return first
endfunction

function! s:ParseStatement(p) abort
  let token = s:Peek(a:p)
  if s:AtWord(a:p, 'IF')
    let kw = s:Take(a:p)
    let branches = []
    let cond = s:ParseExpression(a:p)
    let then_tok = s:ExpectWord(a:p, 'THEN')
    call add(branches, {
          \ 'kw': kw, 'cond': cond, 'then_tok': then_tok,
          \ 'body': s:ParseStatementSequence(a:p, ['ELSIF', 'ELSE', 'END'])})
    while empty(a:p.error) && s:AtWord(a:p, 'ELSIF')
      let elsif_tok = s:Take(a:p)
      let elsif_cond = s:ParseExpression(a:p)
      let elsif_then = s:ExpectWord(a:p, 'THEN')
      call add(branches, {
            \ 'kw': elsif_tok, 'cond': elsif_cond, 'then_tok': elsif_then,
            \ 'body': s:ParseStatementSequence(a:p, ['ELSIF', 'ELSE', 'END'])})
    endwhile
    let else_part = {}
    if s:AtWord(a:p, 'ELSE')
      let else_kw = s:Take(a:p)
      let else_part = {
            \ 'kw': else_kw,
            \ 'body': s:ParseStatementSequence(a:p, ['END'])}
    endif
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('if_stmt', kw)
    let node.branches = branches
    let node.else_part = else_part
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'CASE')
    let kw = s:Take(a:p)
    let expr = s:ParseExpression(a:p)
    let of_tok = s:ExpectWord(a:p, 'OF')
    let branches = []
    while empty(a:p.error)
      if s:AtWord(a:p, 'ELSE') || s:AtWord(a:p, 'END')
        break
      endif
      let labels = []
      let label_seps = []
      while empty(a:p.error)
        call add(labels, s:ParseCaseLabel(a:p))
        if s:At(a:p, ',')
          call add(label_seps, s:Take(a:p))
          continue
        endif
        break
      endwhile
      let colon = s:Expect(a:p, ':')
      let body = s:ParseStatementSequence(a:p, ['ELSE', 'END', '|'])
      let branch = {
            \ 'labels': labels, 'label_seps': label_seps,
            \ 'colon': colon, 'body': body}
      if s:At(a:p, '|')
        let branch.pipe = s:Take(a:p)
        call add(branches, branch)
        continue
      endif
      call add(branches, branch)
      break
    endwhile
    let else_part = {}
    if s:AtWord(a:p, 'ELSE')
      let else_kw = s:Take(a:p)
      let else_part = {'kw': else_kw, 'body': s:ParseStatementSequence(a:p, ['END'])}
    endif
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('case_stmt', kw)
    let node.expr = expr
    let node.of_tok = of_tok
    let node.branches = branches
    let node.else_part = else_part
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'WHILE')
    let kw = s:Take(a:p)
    let cond = s:ParseExpression(a:p)
    let do_tok = s:ExpectWord(a:p, 'DO')
    let body = s:ParseStatementSequence(a:p, ['ELSIF', 'ELSE', 'END'])
    let branches = []
    while empty(a:p.error) && s:AtWord(a:p, 'ELSIF')
      let elsif_tok = s:Take(a:p)
      let elsif_cond = s:ParseExpression(a:p)
      let elsif_do = s:ExpectWord(a:p, 'DO')
      call add(branches, {
            \ 'kw': elsif_tok, 'cond': elsif_cond, 'do_tok': elsif_do,
            \ 'body': s:ParseStatementSequence(a:p, ['ELSIF', 'ELSE', 'END'])})
    endwhile
    let else_part = {}
    if s:AtWord(a:p, 'ELSE')
      let else_kw = s:Take(a:p)
      let else_part = {'kw': else_kw, 'body': s:ParseStatementSequence(a:p, ['END'])}
    endif
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('while_stmt', kw)
    let node.cond = cond
    let node.do_tok = do_tok
    let node.body = body
    let node.branches = branches
    let node.else_part = else_part
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'REPEAT')
    let kw = s:Take(a:p)
    let body = s:ParseStatementSequence(a:p, ['UNTIL'])
    let until_tok = s:ExpectWord(a:p, 'UNTIL')
    let cond = s:ParseExpression(a:p)
    let node = s:Node('repeat_stmt', kw)
    let node.body = body
    let node.until_tok = until_tok
    let node.cond = cond
    return s:EndNode(node, s:Peek(a:p, -1))
  endif

  if s:AtWord(a:p, 'FOR')
    let kw = s:Take(a:p)
    let var = s:ExpectIdent(a:p)
    let assign = s:Expect(a:p, ':=')
    let from = s:ParseExpression(a:p)
    let to_tok = s:ExpectWord(a:p, 'TO')
    let to = s:ParseExpression(a:p)
    let by_part = {}
    if s:AtWord(a:p, 'BY')
      let by_kw = s:Take(a:p)
      let by_part = {'kw': by_kw, 'expr': s:ParseExpression(a:p)}
    endif
    let do_tok = s:ExpectWord(a:p, 'DO')
    let body = s:ParseStatementSequence(a:p, ['END'])
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('for_stmt', kw)
    let node.var = var
    let node.assign = assign
    let node.from = from
    let node.to_tok = to_tok
    let node.to = to
    let node.by_part = by_part
    let node.do_tok = do_tok
    let node.body = body
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'LOOP')
    let kw = s:Take(a:p)
    let body = s:ParseStatementSequence(a:p, ['END'])
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('loop_stmt', kw)
    let node.body = body
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'WITH')
    let kw = s:Take(a:p)
    let expr = s:ParseExpression(a:p)
    let do_tok = s:ExpectWord(a:p, 'DO')
    let branches = []
    while empty(a:p.error)
      if s:AtWord(a:p, 'ELSE') || s:AtWord(a:p, 'END')
        break
      endif
      let qualifier = s:ParseQualident(a:p)
      let colon = s:Expect(a:p, ':')
      let body = s:ParseStatementSequence(a:p, ['ELSE', 'END', '|'])
      let branch = {'qualifier': qualifier, 'colon': colon, 'body': body}
      if s:At(a:p, '|')
        let branch.pipe = s:Take(a:p)
        call add(branches, branch)
        continue
      endif
      call add(branches, branch)
      break
    endwhile
    let else_part = {}
    if s:AtWord(a:p, 'ELSE')
      let else_kw = s:Take(a:p)
      let else_part = {'kw': else_kw, 'body': s:ParseStatementSequence(a:p, ['END'])}
    endif
    let end_tok = s:ExpectWord(a:p, 'END')
    let node = s:Node('with_stmt', kw)
    let node.expr = expr
    let node.do_tok = do_tok
    let node.branches = branches
    let node.else_part = else_part
    let node.end_tok = end_tok
    return s:EndNode(node, end_tok)
  endif

  if s:AtWord(a:p, 'RETURN')
    let kw = s:Take(a:p)
    let expr = {}
    if !s:At(a:p, ';') && !s:AtWord(a:p, 'END') && !s:AtWord(a:p, 'ELSE') &&
          \ !s:AtWord(a:p, 'ELSIF') && !s:AtWord(a:p, 'UNTIL') &&
          \ !s:At(a:p, '|') && s:Peek(a:p).type !=# 'eof'
      let expr = s:ParseExpression(a:p)
    endif
    let node = s:Node('return_stmt', kw)
    let node.expr = expr
    return s:EndNode(node, s:Peek(a:p, -1))
  endif

  if s:AtWord(a:p, 'EXIT')
    let kw = s:Take(a:p)
    let node = s:Node('exit_stmt', kw)
    return s:EndNode(node, kw)
  endif

  let designator = s:ParseDesignator(a:p)
  if empty(a:p.error) && s:At(a:p, ':=')
    let assign = s:Take(a:p)
    let expr = s:ParseExpression(a:p)
    let node = s:Node('assign_stmt', designator.first)
    let node.designator = designator
    let node.assign = assign
    let node.expr = expr
    return s:EndNode(node, s:Peek(a:p, -1))
  endif
  let node = s:Node('call_stmt', designator.first)
  let node.designator = designator
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseCaseLabel(p) abort
  let first = s:ParseExpression(a:p)
  if s:At(a:p, '..')
    let dots = s:Take(a:p)
    let last = s:ParseExpression(a:p)
    let node = s:Node('case_range', {'line': first.line, 'col': first.col, 'idx': first.start_idx})
    let node.first = first
    let node.dots = dots
    let node.last = last
    return s:EndNode(node, s:Peek(a:p, -1))
  endif
  return first
endfunction

function! s:ParseStatementSequence(p, stops) abort
  let statements = []
  while empty(a:p.error)
    let token = s:Peek(a:p)
    if token.type ==# 'eof' || index(a:stops, token.text) >= 0
      break
    endif
    if token.text ==# ';'
      call s:Take(a:p)
      continue
    endif
    let statement = s:ParseStatement(a:p)
    if empty(statement)
      break
    endif
    if s:At(a:p, ';')
      let statement.semi = s:Take(a:p)
    endif
    call add(statements, statement)
  endwhile
  return statements
endfunction

function! s:ParseProcedureDecl(p, nested) abort
  let kw = s:Peek(a:p)
  if !s:AtWord(a:p, 'PROCEDURE')
    call s:Fail(a:p, "expected 'PROCEDURE', found '" . kw.text . "'", kw)
    return {}
  endif
  let kw = s:Take(a:p)
  let receiver = {}
  if s:At(a:p, '(')
    let open = s:Take(a:p)
    let var_tok = {}
    if s:AtWord(a:p, 'VAR')
      let var_tok = s:Take(a:p)
    endif
    let name = s:ExpectIdent(a:p)
    let colon = s:Expect(a:p, ':')
    let type = s:ParseQualident(a:p)
    let close = s:Expect(a:p, ')')
    let receiver = {
          \ 'open': open, 'var_tok': var_tok, 'name': name,
          \ 'colon': colon, 'type': type, 'close': close}
  endif
  let name = s:ParseIdentDef(a:p)
  let params = {}
  if s:At(a:p, '(')
    let params = s:ParseFormalParameters(a:p)
  endif
  let return_type = {}
  if s:At(a:p, ':')
    let colon = s:Take(a:p)
    let return_type = {'colon': colon, 'type': s:ParseType(a:p)}
  endif
  let semi = s:Accept(a:p, ';')
  let node = s:Node('procedure_decl', kw)
  if !empty(a:p.error)
    return node
  endif
  let node.kw = kw
  let node.receiver = receiver
  let node.name = name
  let node.params = params
  let node.return_type = return_type
  let node.header_semi = semi
  let node.end_semi = {}
  let node.nested = a:nested
  let node.sections = []
  let node.body = []
  let node.end_name = {}
  let node.begin_tok = {}
  let node.end_tok = {}
  let node.has_return_clause = 0
  let node.return_clause = {}

  while empty(a:p.error)
    let token = s:Peek(a:p)
    if token.type ==# 'eof'
      break
    elseif token.text ==# 'BEGIN'
      let begin_tok = s:Take(a:p)
      let body = s:ParseStatementSequence(a:p, ['END'])
      let end_tok = s:ExpectWord(a:p, 'END')
      let end_name = {}
      if s:IsIdentToken(s:Peek(a:p))
        let end_name = s:Take(a:p)
      endif
      let node.begin_tok = begin_tok
      let node.body = body
      let node.end_tok = end_tok
      let node.end_name = end_name
      let node.end_semi = s:Accept(a:p, ';')
      break
    elseif s:AtWord(a:p, 'RETURN')
      let return_kw = s:Take(a:p)
      let return_expr = {}
      if !s:AtWord(a:p, 'END') && !s:AtWord(a:p, 'ELSE') &&
            \ !s:AtWord(a:p, 'ELSIF') && !s:AtWord(a:p, 'UNTIL') &&
            \ !s:At(a:p, '|') && s:Peek(a:p).type !=# 'eof'
        let return_expr = s:ParseExpression(a:p)
      endif
      let end_tok = s:ExpectWord(a:p, 'END')
      let end_name = {}
      if s:IsIdentToken(s:Peek(a:p))
        let end_name = s:Take(a:p)
      endif
      let node.return_kw = return_kw
      let node.has_return_clause = 1
      let node.return_clause = return_expr
      let node.end_tok = end_tok
      let node.end_name = end_name
      let node.end_semi = s:Accept(a:p, ';')
      break
    elseif s:AtWord(a:p, 'END')
      let end_tok = s:Take(a:p)
      let end_name = {}
      if s:IsIdentToken(s:Peek(a:p))
        let end_name = s:Take(a:p)
      endif
      let node.end_tok = end_tok
      let node.end_name = end_name
      let node.end_semi = s:Accept(a:p, ';')
      break
    elseif index(['CONST', 'TYPE', 'VAR', 'PROCEDURE'], token.text) >= 0
      let section = s:ParseDeclarationSection(a:p, 1)
      call add(node.sections, section)
      if empty(section.items)
        break
      endif
    else
      call s:Fail(a:p, "expected declaration, 'BEGIN', 'RETURN' or 'END', found '" . token.text . "'", token)
      break
    endif
  endwhile
  if empty(get(node, 'end_tok', {}))
    call s:Fail(a:p, "expected 'END' in procedure '" . name.name.text . "'", s:Peek(a:p))
  endif
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:ParseDeclarationSection(p, nested) abort
  let kw = s:Peek(a:p)
  let node = s:Node('section', kw)
  let node.kw = kw
  let node.kind = kw.text
  let node.items = []
  if kw.text ==# 'PROCEDURE'
    let node.items = [s:ParseProcedureDecl(a:p, a:nested)]
    return node
  endif
  let kw = s:Take(a:p)
  while empty(a:p.error)
    let token = s:Peek(a:p)
    if token.type ==# 'eof' ||
          \ index(['CONST', 'TYPE', 'VAR', 'BEGIN', 'PROCEDURE', 'RETURN', 'END'], token.text) >= 0
      break
    endif
    if kw.text ==# 'CONST'
      let item = s:ParseConstDecl(a:p)
    elseif kw.text ==# 'TYPE'
      let item = s:ParseTypeDecl(a:p)
    else
      let item = s:ParseVarDecl(a:p)
    endif
    if empty(item)
      break
    endif
    if s:At(a:p, ';')
      let item.semi = s:Take(a:p)
    endif
    call add(node.items, item)
  endwhile
  return node
endfunction

function! s:ParseImportList(p) abort
  let items = []
  let seps = []
  while empty(a:p.error)
    let token = s:Peek(a:p)
    if token.type ==# 'eof' || token.text ==# ';'
      break
    endif
    let local = s:ExpectIdent(a:p)
    let alias = {}
    let module = local
    if s:At(a:p, ':=')
      let alias = s:Take(a:p)
      let module = s:ExpectIdent(a:p)
    endif
    call add(items, {'local': local, 'alias': alias, 'module': module})
    if s:At(a:p, ',')
      call add(seps, s:Take(a:p))
      continue
    endif
    break
  endwhile
  return {'items': items, 'seps': seps}
endfunction

function! s:ParseModule(p) abort
  let kw = s:Take(a:p)
  if kw.text !=# 'MODULE'
    call s:Fail(a:p, "expected 'MODULE', found '" . kw.text . "'", kw)
    return {}
  endif
  let name = s:ExpectIdent(a:p)
  let semi = s:Expect(a:p, ';')
  let node = s:Node('module', kw)
  let node.kw = kw
  let node.name = name
  let node.semi = semi
  let node.imports = {}
  let node.sections = []
  let node.body = []
  let node.end_name = {}

  if s:AtWord(a:p, 'IMPORT')
    let import_kw = s:Take(a:p)
    let list = s:ParseImportList(a:p)
    let import_semi = s:Expect(a:p, ';')
    let node.imports = {
          \ 'kw': import_kw, 'items': list.items,
          \ 'seps': list.seps, 'semi': import_semi}
  endif
  if s:AtWord(a:p, 'EXPORT')
    let export_kw = s:Take(a:p)
    let names = s:ParsePlainIdentList(a:p)
    let export_semi = s:Expect(a:p, ';')
    let node.exports = {'kw': export_kw, 'names': names, 'semi': export_semi}
  endif

  while empty(a:p.error)
    let token = s:Peek(a:p)
    if token.type ==# 'eof'
      break
    elseif token.text ==# 'BEGIN'
      let begin_tok = s:Take(a:p)
      let body = s:ParseStatementSequence(a:p, ['END'])
      let end_tok = s:ExpectWord(a:p, 'END')
      let end_name = s:ExpectIdent(a:p)
      let dot = s:Expect(a:p, '.')
      let node.begin_tok = begin_tok
      let node.body = body
      let node.end_tok = end_tok
      let node.end_name = end_name
      let node.dot = dot
      break
    elseif index(['CONST', 'TYPE', 'VAR', 'PROCEDURE'], token.text) >= 0
      let section = s:ParseDeclarationSection(a:p, 0)
      call add(node.sections, section)
      if empty(section.items)
        break
      endif
    elseif token.text ==# 'END'
      let end_tok = s:Take(a:p)
      let end_name = s:ExpectIdent(a:p)
      let dot = s:Expect(a:p, '.')
      let node.begin_tok = {}
      let node.body = []
      let node.end_tok = end_tok
      let node.end_name = end_name
      let node.dot = dot
      break
    else
      call s:Fail(a:p, "expected declaration or 'BEGIN', found '" . token.text . "'", token)
      break
    endif
  endwhile

  if empty(get(node, 'end_tok', {}))
    call s:Fail(a:p, "expected 'END' in module '" . name.text . "'", s:Peek(a:p))
  endif
  return s:EndNode(node, s:Peek(a:p, -1))
endfunction

function! s:Indent(level) abort
  return repeat("\t", max([0, a:level]))
endfunction

function! s:TabStop() abort
  return &tabstop > 0 ? &tabstop : 8
endfunction

function! s:NextTabStop(column) abort
  let stop = s:TabStop()
  return (a:column / stop + 1) * stop
endfunction

function! s:TextWidth(text) abort
  let width = 0
  let parts = split(a:text, "\t", 1)
  for index in range(len(parts))
    let width += strdisplaywidth(parts[index])
    if index < len(parts) - 1
      let width = s:NextTabStop(width)
    endif
  endfor
  return width
endfunction


function! s:RenderQualident(node, width, indent, depth) abort
  let text = a:node.first.text
  for item in a:node.rest
    let text .= '.' . item.name.text
  endfor
  return text
endfunction

function! s:RenderDesignator(node, width, indent, depth) abort
  let text = a:node.first.text
  for item in a:node.items
    if item.kind ==# 'select'
      let text .= '.' . item.name.text
    elseif item.kind ==# 'deref'
      let text .= '^'
    elseif item.kind ==# 'index'
      let parts = []
      for index in range(len(item.indices))
        call add(parts, s:RenderExpression(item.indices[index], a:width, a:indent, a:depth))
      endfor
      let text .= '[' . join(parts, ', ') . ']'
    elseif item.kind ==# 'call'
      let parts = []
      for index in range(len(item.args))
        call add(parts, s:RenderExpression(item.args[index], a:width, a:indent, a:depth))
      endfor
      let text .= '(' . join(parts, ', ') . ')'
    endif
  endfor
  return text
endfunction

function! s:UnwrapParens(node) abort
  let node = a:node
  while !empty(node) && get(node, 'kind', '') ==# 'paren'
    let node = node.expr
  endwhile
  return node
endfunction

function! s:ExpressionNeedsParens(node, context) abort
  let kind = get(a:node, 'kind', '')
  if a:context ==# 'root'
    return 0
  elseif a:context ==# 'relation'
    return kind ==# 'relation'
  elseif a:context ==# 'add_first' || a:context ==# 'add_first_signed'
    return kind ==# 'relation' ||
          \ (a:context ==# 'add_first_signed' && kind ==# 'additive')
  elseif a:context ==# 'add_rest'
    return kind ==# 'relation' || kind ==# 'additive'
  elseif a:context ==# 'mul_left'
    return kind ==# 'relation' || kind ==# 'additive'
  elseif a:context ==# 'mul_right'
    return kind ==# 'relation' || kind ==# 'additive' || kind ==# 'binary'
  elseif a:context ==# 'unary'
    return kind ==# 'relation' || kind ==# 'additive' || kind ==# 'binary'
  endif
  return 0
endfunction

function! s:RenderExpression(node, width, indent, depth, ...) abort
  if empty(a:node)
    return ''
  endif
  let context = a:0 ? a:1 : 'root'
  let node = s:UnwrapParens(a:node)
  if empty(node)
    return ''
  endif
  let kind = node.kind
  let text = ''
  if kind ==# 'atom'
    let text = node.token.text
  elseif kind ==# 'qualident'
    let text = s:RenderQualident(node, a:width, a:indent, a:depth)
  elseif kind ==# 'designator'
    let text = s:RenderDesignator(node, a:width, a:indent, a:depth)
  elseif kind ==# 'unary'
    let operand = s:RenderExpression(node.expr, a:width, a:indent, a:depth, 'unary')
    if node.op.text ==# 'NOT'
      let text = 'NOT ' . operand
    else
      let text = node.op.text . operand
    endif
  elseif kind ==# 'set'
    let parts = []
    for element in node.elements
      call add(parts, s:RenderExpression(element, a:width, a:indent, a:depth, 'root'))
    endfor
    let text = '{' . join(parts, ', ') . '}'
  elseif kind ==# 'set_of'
    let parts = []
    for element in node.elements
      call add(parts, s:RenderExpression(element, a:width, a:indent, a:depth, 'root'))
    endfor
    let text = s:RenderDesignator(node.designator, a:width, a:indent, a:depth) .
          \ '{' . join(parts, ', ') . '}'
  elseif kind ==# 'range' || kind ==# 'case_range'
    let text = s:RenderExpression(node.first, a:width, a:indent, a:depth, 'root') . '..' .
          \ s:RenderExpression(node.last, a:width, a:indent, a:depth, 'root')
  elseif kind ==# 'binary'
    let text = s:RenderExpression(node.factors[0], a:width, a:indent, a:depth, 'mul_left')
    for index in range(len(node.operators))
      let op = node.operators[index].text
      let right = s:RenderExpression(node.factors[index + 1], a:width, a:indent, a:depth, 'mul_right')
      let text .= ' ' . op . ' ' . right
    endfor
  elseif kind ==# 'additive'
    let first_context = empty(node.sign) ? 'add_first' : 'add_first_signed'
    let text = s:RenderExpression(node.terms[0], a:width, a:indent, a:depth, first_context)
    if !empty(node.sign)
      let text = node.sign.text . text
    endif
    for index in range(len(node.operators))
      let op = node.operators[index].text
      let right = s:RenderExpression(node.terms[index + 1], a:width, a:indent, a:depth, 'add_rest')
      let text .= ' ' . op . ' ' . right
    endfor
  elseif kind ==# 'relation'
    let text = s:RenderExpression(node.left, a:width, a:indent, a:depth, 'relation') . ' ' .
          \ node.op.text . ' ' .
          \ s:RenderExpression(node.right, a:width, a:indent, a:depth, 'relation')
  endif
  if s:ExpressionNeedsParens(node, context)
    return '(' . text . ')'
  endif
  return text
endfunction

function! s:RenderIdentDef(node) abort
  let text = a:node.name.text
  if !empty(a:node.mark)
    let text .= a:node.mark.text
  endif
  return text
endfunction

function! s:RenderFormalParameters(params, width, indent, depth) abort
  if empty(a:params)
    return ''
  endif
  let flat = '('
  let sections = []
  for section in a:params.sections
    let names = map(copy(section.names.items), 'v:val.text')
    let prefix = empty(section.var_tok) ? '' : 'VAR '
    call add(sections, prefix . join(names, ', ') . ' : ' .
          \ s:RenderType(section.type, a:width, a:indent, a:depth))
  endfor
  let flat .= join(sections, '; ') . ')'
  if !empty(a:params.return_type)
    let flat .= ' : ' . s:RenderType(a:params.return_type.type, a:width, a:indent, a:depth)
  endif
  if s:TextWidth(s:Indent(a:indent) . flat) <= a:width
    return flat
  endif
  let lines = ['(']
  for index in range(len(sections))
    let suffix = index == len(sections) - 1 ? ')' : ';'
    if index == len(sections) - 1 && !empty(a:params.return_type)
      let suffix .= ' : ' . s:RenderType(a:params.return_type.type, a:width, a:indent, a:depth)
    endif
    call add(lines, s:Indent(a:indent + 1) . sections[index] . suffix)
  endfor
  return join(lines, "\n")
endfunction

function! s:RenderType(node, width, indent, depth) abort
  if empty(a:node)
    return ''
  endif
  let prefix = ''
  if !empty(a:node.modifiers)
    let prefix = join(map(copy(a:node.modifiers), 'v:val.text'), ' ') . ' '
  endif
  let kind = a:node.kind
  if kind ==# 'qualident_type'
    return prefix . s:RenderQualident(a:node.name, a:width, a:indent, a:depth)
  elseif kind ==# 'array_type'
    let lengths = []
    for length in a:node.lengths
      call add(lengths, s:RenderExpression(length, a:width, a:indent, a:depth))
    endfor
    let array_prefix = 'ARRAY'
    if !empty(lengths)
      let array_prefix .= ' ' . join(lengths, ', ')
    endif
    return prefix . array_prefix . ' OF ' .
          \ s:RenderType(a:node.element, a:width, a:indent, a:depth)
  elseif kind ==# 'pointer_type'
    return prefix . 'POINTER TO ' .
          \ s:RenderType(a:node.target, a:width, a:indent, a:depth)
  elseif kind ==# 'proc_type'
    let text = prefix . 'PROCEDURE'
    if !empty(a:node.params)
      let text .= s:RenderFormalParameters(a:node.params, a:width, a:indent, a:depth)
    elseif !empty(a:node.return_type)
      let text .= ' : ' . s:RenderType(a:node.return_type.type, a:width, a:indent, a:depth)
    endif
    return text
  elseif kind ==# 'record_type'
    return prefix . s:RenderRecord(a:node, a:width, a:indent, a:depth)
  endif
  return ''
endfunction

function! s:AlignColumn(parts, indent) abort
  let max_width = 0
  for part in a:parts
    let max_width = max([max_width, s:TextWidth(s:Indent(a:indent) . part.left)])
  endfor
  return s:NextTabStop(max_width)
endfunction

function! s:AlignmentTabs(part, indent, target) abort
  let column = s:TextWidth(s:Indent(a:indent) . a:part.left)
  let tabs = 0
  while column < a:target
    let column = s:NextTabStop(column)
    let tabs += 1
  endwhile
  return max([1, tabs])
endfunction

function! s:RenderRecordFieldGroup(fields, width, indent, depth, last_group) abort
  let parts = []
  for index in range(len(a:fields))
    let field = a:fields[index]
    call add(parts, {
          \ 'left': join(map(copy(field.names.items), 's:RenderIdentDef(v:val)'), ', '),
          \ 'right': s:RenderType(field.type, a:width, a:indent, a:depth),
          \ 'field': field,
          \ 'index': index})
  endfor
  let target = s:AlignColumn(parts, a:indent)
  let lines = []
  for index in range(len(parts))
    let part = parts[index]
    let suffix = ''
    if !a:last_group || part.index < len(a:fields) - 1
      let suffix = ';'
    endif
    let tabs = s:AlignmentTabs(part, a:indent, target)
    let text = part.left . repeat("\t", tabs) . ': ' . part.right . suffix
    call extend(lines, s:WrapPrefixed(a:indent, text, a:width))
  endfor
  return lines
endfunction

function! s:RenderRecord(node, width, indent, depth) abort
  let head = 'RECORD'
  if !empty(a:node.base)
    let head .= ' (' . s:RenderQualident(a:node.base.name, a:width, a:indent, a:depth) . ')'
  endif
  let lines = [head]
  if !empty(a:node.fields)
    let groups = s:DeclarationGroups(a:node.fields)
    for group_index in range(len(groups))
      let group = groups[group_index]
      let last_group = empty(a:node.variant) && group_index == len(groups) - 1
      call extend(lines, s:RenderRecordFieldGroup(group, a:width,
            \ a:indent + 1, a:depth + 1, last_group))
    endfor
  endif
  if !empty(a:node.variant)
    let variant = a:node.variant
    let vhead = 'CASE '
    if !empty(variant.tag_name)
      let vhead .= variant.tag_name.text . ' : '
    endif
    let vhead .= s:RenderQualident(variant.tag_type, a:width, a:indent, a:depth) . ' OF'
    call add(lines, s:Indent(a:indent + 1) . vhead)
    for index in range(len(variant.variants))
      let item = variant.variants[index]
      let labels = []
      for label in item.labels
        call add(labels, s:RenderExpression(label, a:width, a:indent, a:depth))
      endfor
      let branch_prefix = index == 0 ? '' : '| '
      call add(lines, s:Indent(a:indent + 2) . branch_prefix . join(labels, ', ') . ':')
      if !empty(item.fields)
        let groups = s:DeclarationGroups(item.fields)
        for group_index in range(len(groups))
          let group = groups[group_index]
          call extend(lines, s:RenderRecordFieldGroup(group, a:width,
                \ a:indent + 3, a:depth + 1, group_index == len(groups) - 1))
        endfor
      endif
    endfor
    if !empty(variant.else_part)
      call add(lines, s:Indent(a:indent + 2) . 'ELSE')
      if !empty(variant.else_part.fields)
        let groups = s:DeclarationGroups(variant.else_part.fields)
        for group_index in range(len(groups))
          let group = groups[group_index]
          call extend(lines, s:RenderRecordFieldGroup(group, a:width,
                \ a:indent + 3, a:depth + 1, group_index == len(groups) - 1))
        endfor
      endif
    endif
    call add(lines, s:Indent(a:indent + 1) . 'END')
  endif
  call add(lines, s:Indent(a:indent) . 'END')
  return join(lines, "\n")
endfunction

function! s:WrapPrefixed(indent, text, width) abort
  let prefix = s:Indent(a:indent)
  let full = prefix . a:text
  if s:TextWidth(full) <= a:width || stridx(a:text, "\n") >= 0
    return split(full, "\n", 1)
  endif
  let result = []
  let rest = a:text
  let current_indent = a:indent
  while s:TextWidth(s:Indent(current_indent) . rest) > a:width
    let cut = -1
    let pos = 0
    while pos < strlen(rest)
      let pos = match(rest, '\m[ ,;:=+\-*/<>()\[\]|]', pos)
      if pos < 0 ||
            \ s:TextWidth(s:Indent(current_indent) . strpart(rest, 0, pos + 1)) > a:width
        break
      endif
      let cut = pos
      let pos += 1
    endwhile
    if cut <= 0
      break
    endif
    call add(result, s:Indent(current_indent) . strpart(rest, 0, cut + 1))
    let rest = substitute(strpart(rest, cut + 1), '\m^\s\+', '', '')
    let current_indent = a:indent + 1
  endwhile
  call add(result, s:Indent(current_indent) . rest)
  return result
endfunction

function! s:RenderImport(imports, width, indent, depth) abort
  let parts = []
  for item in a:imports.items
    let text = item.local.text
    if !empty(item.alias)
      let text .= ' := ' . item.module.text
    endif
    call add(parts, text)
  endfor
  return s:WrapPrefixed(a:indent, 'IMPORT ' . join(parts, ', ') . ';', a:width)
endfunction

function! s:RenderIdentList(items) abort
  return join(map(copy(a:items), 's:RenderIdentDef(v:val)'), ', ')
endfunction

function! s:RenderDeclarationParts(item, width, indent, depth) abort
  let kind = a:item.kind
  if kind ==# 'const_decl'
    return {'left': s:RenderIdentDef(a:item.name), 'op': '=',
          \ 'right': s:RenderExpression(a:item.expr, a:width, a:indent, a:depth)}
  elseif kind ==# 'type_decl'
    return {'left': s:RenderIdentDef(a:item.name), 'op': '=',
          \ 'right': s:RenderType(a:item.type, a:width, a:indent, a:depth)}
  elseif kind ==# 'var_decl'
    return {'left': s:RenderIdentList(a:item.names.items), 'op': ':',
          \ 'right': s:RenderType(a:item.type, a:width, a:indent, a:depth)}
  endif
  return {}
endfunction

function! s:RenderDeclarationGroup(items, width, indent, depth) abort
  let parts = []
  for item in a:items
    let part = s:RenderDeclarationParts(item, a:width, a:indent, a:depth)
    if empty(part)
      continue
    endif
    call add(parts, part)
  endfor
  let target = s:AlignColumn(parts, a:indent)
  let lines = []
  for index in range(len(parts))
    let part = parts[index]
    let tabs = s:AlignmentTabs(part, a:indent, target)
    let text = part.left . repeat("\t", tabs) . part.op . ' ' . part.right
    call extend(lines, s:WrapPrefixed(a:indent, text, a:width))
    let lines[-1] .= ';'
  endfor
  return lines
endfunction

function! s:DeclarationGroups(items) abort
  let groups = []
  let current = []
  for item in a:items
    if !empty(current) && item.line > current[-1].end_line + 1
      call add(groups, current)
      let current = []
    endif
    call add(current, item)
  endfor
  if !empty(current)
    call add(groups, current)
  endif
  return groups
endfunction

function! s:RenderSection(section, width, indent, depth) abort
  let lines = []
  if a:section.kind ==# 'PROCEDURE'
    for item in a:section.items
      call extend(lines, s:RenderProcedure(item, a:width, a:indent, a:depth))
    endfor
    return lines
  endif
  call add(lines, s:Indent(a:indent) . a:section.kind)
  if empty(a:section.items)
    return lines
  endif
  for group in s:DeclarationGroups(a:section.items)
    call extend(lines, s:RenderDeclarationGroup(group, a:width, a:indent + 1, a:depth))
  endfor
  return lines
endfunction

function! s:RenderProcedure(node, width, indent, depth) abort
  let header = 'PROCEDURE '
  if !empty(a:node.receiver)
    let receiver = a:node.receiver
    let prefix = empty(receiver.var_tok) ? '' : 'VAR '
    let header .= '(' . prefix . receiver.name.text . ' : ' .
          \ s:RenderQualident(receiver.type, a:width, a:indent, a:depth) . ') '
  endif
  let header .= s:RenderIdentDef(a:node.name)
  if !empty(a:node.params)
    let header .= s:RenderFormalParameters(a:node.params, a:width, a:indent, a:depth)
  elseif !empty(a:node.return_type)
    let header .= ' : ' .
          \ s:RenderType(a:node.return_type.type, a:width, a:indent, a:depth)
  endif
  let lines = s:WrapPrefixed(a:indent, header . ';', a:width)
  for section in a:node.sections
    call extend(lines, s:RenderSection(section, a:width, a:indent + 1, a:depth + 1))
  endfor
  if !empty(a:node.begin_tok)
    call add(lines, s:Indent(a:indent) . 'BEGIN')
    call extend(lines, s:RenderStatements(a:node.body, a:width, a:indent + 1, a:depth + 1))
  elseif a:node.has_return_clause
    call extend(lines, s:RenderReturnClause(a:node, a:indent, a:width, a:depth))
  endif
  let end_text = s:Indent(a:indent) . 'END'
  if !empty(a:node.end_name)
    let end_text .= ' ' . a:node.end_name.text
  endif
  let end_text .= ';'
  call add(lines, end_text)
  return lines
endfunction

function! s:RenderReturnClause(node, indent, width, depth) abort
  let text = 'RETURN'
  if !empty(a:node.return_clause)
    let text .= ' ' . s:RenderExpression(a:node.return_clause, a:width, a:indent, a:depth)
  endif
  return s:WrapPrefixed(a:indent, text, a:width)
endfunction

function! s:RenderStatements(statements, width, indent, depth) abort
  let lines = []
  for index in range(len(a:statements))
    let statement = a:statements[index]
    let statement_lines = s:RenderStatement(statement, a:width, a:indent, a:depth)
    if !empty(statement_lines) && index < len(a:statements) - 1
      let statement_lines[-1] .= ';'
    endif
    call extend(lines, statement_lines)
  endfor
  return lines
endfunction


function! s:RenderStatement(stmt, width, indent, depth) abort
  let kind = a:stmt.kind
  if kind ==# 'assign_stmt'
    let text = s:RenderDesignator(a:stmt.designator, a:width, a:indent, a:depth) .
          \ ' := ' . s:RenderExpression(a:stmt.expr, a:width, a:indent, a:depth)
    return s:WrapPrefixed(a:indent, text, a:width)
  elseif kind ==# 'call_stmt'
    let text = s:RenderDesignator(a:stmt.designator, a:width, a:indent, a:depth)
    return s:WrapPrefixed(a:indent, text, a:width)
  elseif kind ==# 'return_stmt'
    let text = 'RETURN'
    if !empty(a:stmt.expr)
      let text .= ' ' . s:RenderExpression(a:stmt.expr, a:width, a:indent, a:depth)
    endif
    return s:WrapPrefixed(a:indent, text, a:width)
  elseif kind ==# 'exit_stmt'
    return [s:Indent(a:indent) . 'EXIT']
  elseif kind ==# 'if_stmt'
    let lines = []
    for index in range(len(a:stmt.branches))
      let branch = a:stmt.branches[index]
      let word = index == 0 ? 'IF' : 'ELSIF'
      let text = word . ' ' . s:RenderExpression(branch.cond, a:width, a:indent, a:depth) . ' THEN'
      call extend(lines, s:WrapPrefixed(a:indent, text, a:width))
      call extend(lines, s:RenderStatements(branch.body, a:width, a:indent + 1, a:depth + 1))
    endfor
    if !empty(a:stmt.else_part)
      call add(lines, s:Indent(a:indent) . 'ELSE')
      call extend(lines, s:RenderStatements(a:stmt.else_part.body, a:width, a:indent + 1, a:depth + 1))
    endif
    call add(lines, s:Indent(a:indent) . 'END')
    return lines
  elseif kind ==# 'case_stmt'
    let lines = []
    let head = 'CASE ' . s:RenderExpression(a:stmt.expr, a:width, a:indent, a:depth) . ' OF'
    call extend(lines, s:WrapPrefixed(a:indent, head, a:width))
    for index in range(len(a:stmt.branches))
      let branch = a:stmt.branches[index]
      let labels = []
      for label in branch.labels
        call add(labels, s:RenderExpression(label, a:width, a:indent, a:depth))
      endfor
      let branch_prefix = index == 0 ? '' : '| '
      call extend(lines, s:WrapPrefixed(a:indent + 1,
            \ branch_prefix . join(labels, ', ') . ':', a:width))
      call extend(lines, s:RenderStatements(branch.body, a:width, a:indent + 2, a:depth + 1))
    endfor
    if !empty(a:stmt.else_part)
      call add(lines, s:Indent(a:indent + 1) . 'ELSE')
      call extend(lines, s:RenderStatements(a:stmt.else_part.body, a:width, a:indent + 2, a:depth + 1))
    endif
    call add(lines, s:Indent(a:indent) . 'END')
    return lines
  elseif kind ==# 'while_stmt'
    let lines = []
    let head = 'WHILE ' . s:RenderExpression(a:stmt.cond, a:width, a:indent, a:depth) . ' DO'
    call extend(lines, s:WrapPrefixed(a:indent, head, a:width))
    call extend(lines, s:RenderStatements(a:stmt.body, a:width, a:indent + 1, a:depth + 1))
    for branch in a:stmt.branches
      let head = 'ELSIF ' . s:RenderExpression(branch.cond, a:width, a:indent, a:depth) . ' DO'
      call extend(lines, s:WrapPrefixed(a:indent, head, a:width))
      call extend(lines, s:RenderStatements(branch.body, a:width, a:indent + 1, a:depth + 1))
    endfor
    if !empty(a:stmt.else_part)
      call add(lines, s:Indent(a:indent) . 'ELSE')
      call extend(lines, s:RenderStatements(a:stmt.else_part.body, a:width, a:indent + 1, a:depth + 1))
    endif
    call add(lines, s:Indent(a:indent) . 'END')
    return lines
  elseif kind ==# 'repeat_stmt'
    let lines = [s:Indent(a:indent) . 'REPEAT']
    call extend(lines, s:RenderStatements(a:stmt.body, a:width, a:indent + 1, a:depth + 1))
    let until_text = 'UNTIL ' . s:RenderExpression(a:stmt.cond, a:width, a:indent, a:depth)
    call extend(lines, s:WrapPrefixed(a:indent, until_text, a:width))
    return lines
  elseif kind ==# 'for_stmt'
    let lines = []
    let head = 'FOR ' . a:stmt.var.text . ' := ' .
          \ s:RenderExpression(a:stmt.from, a:width, a:indent, a:depth) .
          \ ' TO ' . s:RenderExpression(a:stmt.to, a:width, a:indent, a:depth)
    if !empty(a:stmt.by_part)
      let head .= ' BY ' . s:RenderExpression(a:stmt.by_part.expr, a:width, a:indent, a:depth)
    endif
    let head .= ' DO'
    call extend(lines, s:WrapPrefixed(a:indent, head, a:width))
    call extend(lines, s:RenderStatements(a:stmt.body, a:width, a:indent + 1, a:depth + 1))
    call add(lines, s:Indent(a:indent) . 'END')
    return lines
  elseif kind ==# 'loop_stmt'
    let lines = [s:Indent(a:indent) . 'LOOP']
    call extend(lines, s:RenderStatements(a:stmt.body, a:width, a:indent + 1, a:depth + 1))
    call add(lines, s:Indent(a:indent) . 'END')
    return lines
  elseif kind ==# 'with_stmt'
    let lines = []
    call extend(lines, s:WrapPrefixed(a:indent,
          \ 'WITH ' . s:RenderExpression(a:stmt.expr, a:width, a:indent, a:depth) . ' DO', a:width))
    for branch in a:stmt.branches
      let text = s:RenderQualident(branch.qualifier, a:width, a:indent, a:depth) . ':'
      call extend(lines, s:WrapPrefixed(a:indent + 1, text, a:width))
      call extend(lines, s:RenderStatements(branch.body, a:width, a:indent + 2, a:depth + 1))
    endfor
    if !empty(a:stmt.else_part)
      call add(lines, s:Indent(a:indent + 1) . 'ELSE')
      call extend(lines, s:RenderStatements(a:stmt.else_part.body, a:width, a:indent + 2, a:depth + 1))
    endif
    call add(lines, s:Indent(a:indent) . 'END')
    return lines
  endif
  return []
endfunction


function! s:RenderModule(module, width) abort
  let lines = ['MODULE ' . a:module.name.text . ';']

  if !empty(a:module.imports)
    call extend(lines, s:RenderImport(a:module.imports, a:width, 1, 1))
  endif
  if has_key(a:module, 'exports')
    call add(lines, s:Indent(1) . 'EXPORT ' . join(map(copy(a:module.exports.names.items), 'v:val.text'), ', ') . ';')
  endif

  for section in a:module.sections
    call extend(lines, s:RenderSection(section, a:width, 1, 1))
  endfor

  if !empty(a:module.begin_tok)
    call add(lines, s:Indent(1) . 'BEGIN')
    call extend(lines, s:RenderStatements(a:module.body, a:width, 2, 1))
  endif
  call add(lines, 'END ' . a:module.end_name.text . '.')
  return lines
endfunction

function! s:AlignTokens(source, output) abort
  let mapping = repeat([-1], len(a:output))
  let source_index = 0
  let output_index = 0
  while output_index < len(a:output) && source_index < len(a:source)
    if a:source[source_index].text ==# a:output[output_index].text
      let mapping[output_index] = source_index
      let source_index += 1
      let output_index += 1
    else
      let source_look = -1
      let source_limit = min([len(a:source) - 1, source_index + 8])
      let probe = source_index + 1
      while probe <= source_limit
        if a:source[probe].text ==# a:output[output_index].text
          let source_look = probe
          break
        endif
        let probe += 1
      endwhile
      let output_look = -1
      let output_limit = min([len(a:output) - 1, output_index + 8])
      let probe = output_index + 1
      while probe <= output_limit
        if a:output[probe].text ==# a:source[source_index].text
          let output_look = probe
          break
        endif
        let probe += 1
      endwhile
      if source_look >= 0 && (output_look < 0 ||
            \ source_look - source_index <= output_look - output_index)
        let source_index = source_look
      elseif output_look >= 0
        let output_index = output_look
      else
        let source_index += 1
        let output_index += 1
      endif
    endif
  endwhile
  return mapping
endfunction

function! s:FindOutToken(out_by_source, from, step, count) abort
  let index = a:from
  while index >= 0 && index < a:count
    if has_key(a:out_by_source, index)
      return a:out_by_source[index]
    endif
    let index += a:step
  endwhile
  return {}
endfunction

function! s:CompareEdits(first, second) abort
  if a:first.start_col > a:second.start_col
    return -1
  elseif a:first.start_col < a:second.start_col
    return 1
  endif
  if a:first.order > a:second.order
    return -1
  elseif a:first.order < a:second.order
    return 1
  endif
  return 0
endfunction

function! s:CompareComments(first, second) abort
  if a:first.src_start != a:second.src_start
    return a:first.src_start < a:second.src_start ? -1 : 1
  endif
  if a:first.order != a:second.order
    return a:first.order < a:second.order ? -1 : 1
  endif
  return 0
endfunction

function! s:Layout(rendered, source_lines, lexed) abort
  let source = join(a:source_lines, "\n")
  let source_tokens = a:lexed.tokens
  let comments = a:lexed.comments

  let out_lexed = s:Tokenize(a:rendered)
  let out_tokens = get(out_lexed, 'tokens', [])
  let mapping = s:AlignTokens(source_tokens, out_tokens)

  let line_tokens = []
  for line in a:rendered
    call add(line_tokens, [])
  endfor
  for token in out_tokens
    if token.line >= 1 && token.line <= len(line_tokens)
      call add(line_tokens[token.line - 1], token)
    endif
  endfor

  let out_source_line = repeat([0], len(out_tokens))
  let forward = 0
  let index = 0
  while index < len(out_tokens)
    if mapping[index] >= 0
      let forward = source_tokens[mapping[index]].line
    endif
    let out_source_line[index] = forward
    let index += 1
  endwhile
  let backward = 0
  let index = len(out_tokens) - 1
  while index >= 0
    if mapping[index] >= 0
      let backward = source_tokens[mapping[index]].line
    endif
    if out_source_line[index] <= 0
      let out_source_line[index] = backward
    endif
    let index -= 1
  endwhile

  let out_by_source = {}
  for index in range(len(out_tokens))
    if mapping[index] >= 0
      let out_by_source[mapping[index]] = out_tokens[index]
    endif
  endfor

  let source_tokens_by_line = {}
  for token in source_tokens
    if !has_key(source_tokens_by_line, token.line)
      let source_tokens_by_line[token.line] = []
    endif
    call add(source_tokens_by_line[token.line], token)
  endfor

  let code_items = []
  let line_nr = 1
  for tokens in line_tokens
    if !empty(tokens)
      let src_start = 0
      let src_end = 0
      for token in tokens
        let src_line = out_source_line[token.idx]
        if src_start <= 0 || src_line < src_start
          let src_start = src_line
        endif
        if src_line > src_end
          let src_end = src_line
        endif
      endfor
      call add(code_items, {
            \ 'kind': 'code',
            \ 'line': line_nr,
            \ 'text': a:rendered[line_nr - 1],
            \ 'src_start': max([1, src_start]),
            \ 'src_end': max([1, src_end]),
            \ 'tokens': tokens})
    endif
    let line_nr += 1
  endfor

  let own_items = []
  let claimed_lines = {}
  let inline_comments = []
  let order = 0
  for comment in comments
    let start_tokens = get(source_tokens_by_line, comment.line, [])
    let end_tokens = get(source_tokens_by_line, comment.end_line, [])
    let own_line = empty(start_tokens) && empty(end_tokens)
    let inline_before = 0
    for token in start_tokens
      if token.end_pos <= comment.start_pos
        let inline_before = 1
        break
      endif
    endfor
    let inline_after = 0
    for token in end_tokens
      if token.start_pos >= comment.end_pos
        let inline_after = 1
        break
      endif
    endfor
    if own_line
      if !has_key(claimed_lines, comment.line)
        let raw_lines = []
        let line = comment.line
        while line <= comment.end_line
          call add(raw_lines, a:source_lines[line - 1])
          let claimed_lines[line] = 1
          let line += 1
        endwhile
        call add(own_items, {
              \ 'kind': 'comment',
              \ 'raw_lines': raw_lines,
              \ 'src_start': comment.line,
              \ 'src_end': comment.end_line,
              \ 'before': comment.before,
              \ 'order': order})
      endif
    else
      if !empty(inline_comments)
            \ && inline_comments[-1].before == comment.before
            \ && inline_comments[-1].line == comment.line
        let group = inline_comments[-1]
        let group.end_line = comment.end_line
        let group.end_pos = comment.end_pos
        let group.text = strpart(source, group.start_pos, group.end_pos - group.start_pos)
        let group.after_space = comment.after_space
        let group.inline_after = inline_after
      else
        call add(inline_comments, {
              \ 'before': comment.before,
              \ 'line': comment.line,
              \ 'end_line': comment.end_line,
              \ 'start_pos': comment.start_pos,
              \ 'end_pos': comment.end_pos,
              \ 'text': comment.text,
              \ 'before_space': comment.before_space,
              \ 'after_space': comment.after_space,
              \ 'inline_before': inline_before,
              \ 'inline_after': inline_after,
              \ 'order': order})
      endif
    endif
    let order += 1
  endfor

  let edits_by_line = {}
  for group in inline_comments
    let prev_out = group.before > 0
          \ ? s:FindOutToken(out_by_source, group.before - 1, -1, len(source_tokens))
          \ : {}
    let next_out = group.before < len(source_tokens)
          \ ? s:FindOutToken(out_by_source, group.before, 1, len(source_tokens))
          \ : {}
    let edit = {}
    if !empty(prev_out) && !empty(next_out) && prev_out.line == next_out.line
      let line_tokens_current = line_tokens[prev_out.line - 1]
      let prev_pos = -1
      let next_pos = -1
      for position in range(len(line_tokens_current))
        if line_tokens_current[position].idx == prev_out.idx
          let prev_pos = position
        endif
        if line_tokens_current[position].idx == next_out.idx
          let next_pos = position
        endif
      endfor
      let prev_end = prev_out.col - 1 + strlen(prev_out.text)
      let next_start = next_out.col - 1
      if next_pos == prev_pos + 1
        let edit = {
              \ 'line': prev_out.line,
              \ 'start_col': prev_end,
              \ 'end_col': next_start,
              \ 'text': group.before_space . group.text . group.after_space}
      else
        let edit = {
              \ 'line': prev_out.line,
              \ 'start_col': prev_end,
              \ 'end_col': prev_end,
              \ 'text': group.before_space . group.text}
      endif
    elseif !empty(prev_out) && (group.inline_before || empty(next_out) || !group.inline_after)
      let line_text = a:rendered[prev_out.line - 1]
      let edit = {
            \ 'line': prev_out.line,
            \ 'start_col': strlen(line_text),
            \ 'end_col': strlen(line_text),
            \ 'text': group.before_space . group.text}
    elseif !empty(next_out)
      let next_start = next_out.col - 1
      let edit = {
            \ 'line': next_out.line,
            \ 'start_col': next_start,
            \ 'end_col': next_start,
            \ 'text': group.text . group.after_space}
    endif
    if !empty(edit)
      let edit.order = group.order
      let key = string(edit.line)
      if !has_key(edits_by_line, key)
        let edits_by_line[key] = []
      endif
      call add(edits_by_line[key], edit)
    endif
  endfor

  let code_texts = copy(a:rendered)
  for key in keys(edits_by_line)
    let line_index = str2nr(key) - 1
    let edits = edits_by_line[key]
    call sort(edits, 's:CompareEdits')
    let text = code_texts[line_index]
    for edit in edits
      let text = strpart(text, 0, edit.start_col) . edit.text . strpart(text, edit.end_col)
    endfor
    let code_texts[line_index] = text
  endfor

  for item in code_items
    let item.text = code_texts[item.line - 1]
  endfor

  let items_by_index = {}
  for item in own_items
    let insert_before = 0
    while insert_before < len(code_items) && code_items[insert_before].src_end < item.src_start
      let insert_before += 1
    endwhile
    let key = string(insert_before)
    if !has_key(items_by_index, key)
      let items_by_index[key] = []
    endif
    call add(items_by_index[key], item)
  endfor

  let items = []
  let index = 0
  while index <= len(code_items)
    let key = string(index)
    if has_key(items_by_index, key)
      let group = items_by_index[key]
      call sort(group, 's:CompareComments')
      call extend(items, group)
    endif
    if index < len(code_items)
      call add(items, code_items[index])
    endif
    let index += 1
  endwhile

  let result = []
  let previous_end = 0
  for item in items
    let line = previous_end + 1
    while line < item.src_start
      if a:source_lines[line - 1] =~# '\m^\s*$'
        call add(result, '')
      endif
      let line += 1
    endwhile
    if item.kind ==# 'comment'
      call extend(result, item.raw_lines)
    else
      call extend(result, split(item.text, "\n", 1))
    endif
    let previous_end = max([previous_end, item.src_end])
  endfor
  let line = previous_end + 1
  while line <= len(a:source_lines)
    if a:source_lines[line - 1] =~# '\m^\s*$'
      call add(result, '')
    endif
    let line += 1
  endwhile
  return result
endfunction

function! oberon#format#Lines(lines, ...) abort
  let width = a:0 ? a:1 : get(g:, 'oberon_format_width', 80)
  let width = str2nr(width)
  if width <= 0
    let width = 80
  endif
  let lexed = s:Tokenize(a:lines)
  if !get(lexed, 'ok', 0)
    return lexed
  endif
  let parser = s:NewParser(lexed)
  let module = s:ParseModule(parser)
  if !empty(parser.error)
    return {'ok': 0, 'error': parser.error}
  endif
  if parser.pos < len(parser.tokens)
    let token = s:Peek(parser)
    return s:Error(token.line, token.col, "unexpected token '" . token.text . "'")
  endif
  let rendered = s:RenderModule(module, width)
  let rendered = map(rendered, 'substitute(v:val, "\\m\\s\\+$", "", "")')
  let lines = s:Layout(rendered, a:lines, lexed)
  return {'ok': 1, 'lines': lines}
endfunction

function! s:RestoreView(view) abort
  if empty(a:view)
    return
  endif
  let top = get(a:view, 'topline', 1)
  let lnum = min([line('$'), max([1, get(a:view, 'lnum', 1)])])
  let top = min([line('$'), max([1, top])])
  call winrestview({'topline': top, 'lnum': lnum,
        \ 'col': get(a:view, 'col', 1)})
endfunction

function! oberon#format#Buffer(...) abort
  let bufnr = a:0 ? str2nr(a:1) : bufnr('%')
  if !bufexists(bufnr)
    return {'ok': 0, 'error': {'line': 0, 'col': 0, 'message': 'buffer does not exist'}}
  endif
  let width = getbufvar(bufnr, 'oberon_format_width',
        \ get(g:, 'oberon_format_width', 80))
  let lines = getbufline(bufnr, 1, '$')
  let result = oberon#format#Lines(lines, width)
  if !get(result, 'ok', 0)
    return result
  endif
  if result.lines ==# lines
    return result
  endif
  if !getbufvar(bufnr, '&modifiable')
    return {'ok': 0, 'error': {'line': 0, 'col': 0,
          \ 'message': 'buffer is not modifiable'}}
  endif
  let view = {}
  if bufnr == bufnr('%') && bufnr == winbufnr(0)
    let view = winsaveview()
  endif
  let old_count = len(lines)
  let was_modifiable = getbufvar(bufnr, '&modifiable')
  call setbufvar(bufnr, '&modifiable', 1)
  if bufnr == bufnr('%')
    call setline(1, result.lines)
    if old_count > len(result.lines)
      silent call deletebufline(bufnr, len(result.lines) + 1, old_count)
    endif
  else
    call setbufline(bufnr, 1, result.lines)
    if len(result.lines) < old_count
      call deletebufline(bufnr, len(result.lines) + 1, old_count)
    endif
  endif
  call setbufvar(bufnr, '&modifiable', was_modifiable)
  if !empty(view) && bufnr == bufnr('%')
    call winrestview(view)
  endif
  return result
endfunction

function! s:ShowError(error) abort
  let location = a:error.line > 0
        \ ? ':' . a:error.line . ':' . a:error.col
        \ : ''
  echohl ErrorMsg
  echomsg 'OberonFormat' . location . ': ' . a:error.message
  echohl None
endfunction

function! oberon#format#Command() abort
  if &filetype !=# 'oberon'
    return
  endif
  let result = oberon#format#Buffer(bufnr('%'))
  if !get(result, 'ok', 0)
    call s:ShowError(result.error)
  endif
endfunction
