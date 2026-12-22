set nocompatible
set hidden
set noswapfile
let s:root = fnamemodify(expand('<sfile>:p'), ':h:h')
execute 'set rtp^=' . fnameescape(s:root)
runtime plugin/oberon.vim
filetype plugin on
syntax on

let s:failures = []
let s:checks = 0

function! s:Check(condition, message) abort
  let s:checks += 1
  if !a:condition
    call add(s:failures, a:message)
  endif
endfunction

function! TestGraphLongEdges() abort
  silent! only
  enew!
  for info in getbufinfo({'bufloaded': 1})
    if info.bufnr != bufnr('%') && getbufvar(info.bufnr, '&filetype') ==# 'oberon'
      execute 'silent! bwipeout! ' . info.bufnr
    endif
  endfor
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE Main; IMPORT A, B, Shared; BEGIN END Main.'], temp . '/Main.obn')
  call writefile(['MODULE A; IMPORT Shared; BEGIN END A.'], temp . '/A.obn')
  call writefile(['MODULE B; IMPORT Shared; BEGIN END B.'], temp . '/B.obn')
  call writefile(['MODULE Shared; BEGIN END Shared.'], temp . '/Shared.obn')

  let previous = getcwd()
  let previous_ascii = g:oberon_graph_ascii
  try
    execute 'cd ' . fnameescape(temp)
    OberonGraph
    let graphwin = filter(getwininfo(), 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
    call win_gotoid(graphwin)
    let main_page = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:"')
    call cursor(main_page.line, get(main_page, 'col', 1))
    call oberon#graph#Activate()
    let text = join(getline(1, '$'), "\n")
    call s:Check(text =~# 'Main.*A' && text =~# '──>',
          \ 'long edge test draws adjacent module arrow')
    call s:Check(text =~# '│ B │' && text =~# '──>│ Shared │',
          \ 'long edge test draws direct arrow from lower module')
    call s:Check(text =~# '┌[^\n]*┐',
          \ 'long edge test preserves module boxes')
    call s:Check(index(getline(1, '$'), 'Connections:') >= 0 &&
          \ index(getline(1, '$'), '  Main ──> A') >= 0 &&
          \ index(getline(1, '$'), '  Main ──> B') >= 0 &&
          \ index(getline(1, '$'), '  Main ──> Shared') >= 0 &&
          \ index(getline(1, '$'), '  A ──> Shared') >= 0 &&
          \ index(getline(1, '$'), '  B ──> Shared') >= 0,
          \ 'long edge test lists internal connections')

    let g:oberon_graph_ascii = 1
    call oberon#graph#Refresh()
    let ascii = join(getline(1, '$'), "\n")
    call s:Check(ascii =~# '->' && ascii !~# '─\|│',
          \ 'long edge test draws ascii arrows only')
    call s:Check(index(getline(1, '$'), '  Main -> A') >= 0,
          \ 'long edge test lists ascii connections')
  finally
    let g:oberon_graph_ascii = previous_ascii
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! s:OpenFirstGraphPage() abort
  OberonGraph
  let graphwin = filter(getwininfo(), 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
  call win_gotoid(graphwin)
  let page_item = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:"')
  call cursor(page_item.line, get(page_item, 'col', 1))
  call oberon#graph#Activate()
endfunction

function! s:ResetGraphFixture() abort
  silent! only
  enew!
  for info in getbufinfo({'bufloaded': 1})
    if info.bufnr != bufnr('%') && getbufvar(info.bufnr, '&filetype') ==# 'oberon'
      execute 'silent! bwipeout! ' . info.bufnr
    endif
  endfor
endfunction

function! TestGraphSharedTrunks() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE Main; IMPORT Alpha, Beta, Gamma, Shared; BEGIN END Main.'], temp . '/Main.obn')
  call writefile(['MODULE Alpha; IMPORT Shared; BEGIN END Alpha.'], temp . '/Alpha.obn')
  call writefile(['MODULE Beta; IMPORT Shared; BEGIN END Beta.'], temp . '/Beta.obn')
  call writefile(['MODULE Gamma; IMPORT Shared; BEGIN END Gamma.'], temp . '/Gamma.obn')
  call writefile(['MODULE Shared; BEGIN END Shared.'], temp . '/Shared.obn')

  let previous = getcwd()
  try
    execute 'cd ' . fnameescape(temp)
    call s:OpenFirstGraphPage()
    let lines = getline(1, '$')
    let main_line = filter(copy(lines), 'v:val =~# "│ Main │"')[0]
    call s:Check(main_line =~# '│ Main │─┬',
          \ 'shared trunk test starts one branch from module')
    call s:Check(join(lines, "\n") !~# '│ *│ *│ *│ *│',
          \ 'shared trunk test avoids per-edge tracks')
    call s:Check(join(lines, "\n") =~# '──>│ Shared │',
          \ 'shared trunk test reaches shared target')
    call s:Check(join(lines, "\n") =~# '├─*──>│ Beta  │',
          \ 'shared trunk test branches to middle target')

    let order_a = join(lines, "\n")
    call writefile(['MODULE Main; IMPORT Shared, Gamma, Beta, Alpha; BEGIN END Main.'], temp . '/Main.obn')
    execute 'edit! ' . fnameescape(temp . '/Main.obn')
    setfiletype oberon
    OberonGraph
    call win_gotoid(filter(getwininfo(), 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid)
    let page_item = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:"')
    call cursor(page_item.line, get(page_item, 'col', 1))
    call oberon#graph#Activate()
    call s:Equal(join(getline(1, '$'), "\n"), order_a,
          \ 'shared trunk test ignores import order')
  finally
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestGraphDirectVerticalEdges() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE A; IMPORT Target; BEGIN END A.'], temp . '/A.obn')
  call writefile(['MODULE B; IMPORT Target; BEGIN END B.'], temp . '/B.obn')
  call writefile(['MODULE Target; BEGIN END Target.'], temp . '/Target.obn')

  let previous = getcwd()
  let previous_ascii = g:oberon_graph_ascii
  try
    execute 'cd ' . fnameescape(temp)
    call s:OpenFirstGraphPage()
    let lines = getline(1, '$')
    let text = join(lines, "\n")
    call s:Check(text =~# '│ A │.*──>│ Target │',
          \ 'direct vertical edge reaches upper target')
    call s:Check(text =~# '│ B │─┘',
          \ 'direct vertical edge starts from lower source')
    let connections_line = index(lines, 'Connections:')
    let diagram_lines = connections_line > 0 ? lines[: connections_line - 2] : lines
    call s:Check(diagram_lines[-1] =~# '└.*┘$' && diagram_lines[-1] !~# '│$',
          \ 'direct vertical edge has no dangling tail')

    let g:oberon_graph_ascii = 1
    call oberon#graph#Refresh()
    let ascii = join(getline(1, '$'), "\n")
    call s:Check(ascii =~# '| B |-+',
          \ 'direct vertical edge uses ascii connector')
    call s:Check(ascii !~# '│',
          \ 'direct vertical edge ascii mode has no unicode verticals')
  finally
    let g:oberon_graph_ascii = previous_ascii
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! s:Equal(actual, expected, message) abort
  call s:Check(a:actual ==# a:expected,
        \ a:message . ' (expected ' . string(a:expected) . ', got ' . string(a:actual) . ')')
endfunction

function! s:Fixture(name) abort
  execute 'edit ' . fnameescape(s:root . '/test/fixtures/' . a:name)
endfunction

function! TestParser() abort
  let data = oberon#parser#Parse(readfile(s:root . '/test/fixtures/FixtureMod.obn'))
  call s:Equal(data.module, 'FixtureMod', 'parser module name')
  call s:Equal(map(copy(data.declarations), 'v:val.name'),
        \ ['ExportedConst', 'HiddenConst', 'ExportedType', 'HiddenType',
        \  'ExportedVar', 'HiddenVar', 'ExportedProc', 'HiddenProc'],
        \ 'parser top-level declarations')
  call s:Equal(map(copy(data.declarations), 'v:val.exported'),
        \ [1, 0, 1, 0, 1, 0, 1, 0], 'parser export marks')
  call s:Equal(data.declarations[2].line, 8, 'parser declaration line')
  call s:Equal(map(copy(data.declarations[6].params), 'v:val.name'),
        \ ['x', 'y', 'buf'], 'parser procedure parameters')
  call s:Equal(map(copy(data.declarations[6].params), 'v:val.mode'),
        \ [0, 0, 1], 'parser parameter modes')
  call s:Equal(map(copy(data.declarations[6].params), 'v:val.type'),
        \ ['INTEGER', 'INTEGER', 'ARRAY OF CHAR'], 'parser parameter types')
  call s:Equal(data.declarations[6].params[2].line, 20, 'parser parameter line')

  let lex = oberon#parser#Parse(readfile(s:root . '/test/fixtures/LexFixture.obn'))
  call s:Equal(map(copy(lex.declarations), 'v:val.name'), ['Real', 'Text', 'Box'],
        \ 'parser ignores comments and strings')
  call s:Equal(lex.declarations[1].line, 7, 'parser keeps real lines')

  let main = oberon#parser#Parse(readfile(s:root . '/test/fixtures/FixtureMain.obn'))
  call s:Equal(map(copy(main.imports), 'v:val.module'),
        \ ['FixtureMod', 'LexFixture', 'Out'], 'parser import targets')
  call s:Equal(main.imports[0].name, 'Alias', 'parser import alias')
endfunction

function! TestPartialParser() abort
  let partial = oberon#parser#Parse([
        \ 'MODULE Partial;',
        \ 'CONST A* = 1; B = 2;',
        \ 'TYPE T* = RECORD x: INTEGER END;',
        \ 'PROCEDURE P*(x: INTEGER): INTEGER;',
        \ '  VAR local: INTEGER;',
        \ '  PROCEDURE Inner; BEGIN END Inner;',
        \ 'BEGIN RETURN x',
        \ ])
  call s:Equal(partial.module, 'Partial', 'partial module name')
  call s:Equal(map(copy(partial.declarations), 'v:val.name'), ['A', 'B', 'T', 'P'],
        \ 'partial declarations survive unfinished procedure')

  let complex = oberon#parser#Parse([
        \ 'MODULE Complex;',
        \ 'TYPE Callback = PROCEDURE (x: INTEGER);',
        \ 'PROCEDURE (VAR self: Obj) Run*(a, b: INTEGER; c: ARRAY OF CHAR;',
        \ '  d: Callback; VAR e: POINTER TO RECORD x: INTEGER END): BOOLEAN;',
        \ 'BEGIN END Run;',
        \ 'PROCEDURE NoParams; BEGIN END NoParams;',
        \ 'END Complex.'])
  call s:Equal(complex.declarations[1].name, 'Run', 'receiver procedure name')
  call s:Equal(map(copy(complex.declarations[1].params), 'v:val.name'),
        \ ['a', 'b', 'c', 'd', 'e'], 'complex procedure parameter names')
  call s:Equal(map(copy(complex.declarations[1].params), 'v:val.mode'),
        \ [0, 0, 0, 0, 1], 'complex procedure parameter modes')
  call s:Equal(map(copy(complex.declarations[1].params), 'v:val.type'),
        \ ['INTEGER', 'INTEGER', 'ARRAY OF CHAR', 'Callback',
        \  'POINTER TO RECORD x : INTEGER END'], 'complex procedure parameter types')
  call s:Equal(complex.declarations[2].params, [], 'parameterless procedure')
endfunction

function! TestDiscovery() abort
  let previous = getcwd()
  try
    execute 'cd ' . fnameescape(s:root . '/test/fixtures')
    call s:Equal(fnamemodify(oberon#index#FindModule('FixtureMod'), ':t'),
          \ 'FixtureMod.obn', 'module found in cwd')
    call s:Check(index(oberon#index#ModuleNames(), 'FixtureMod') >= 0,
          \ 'module list includes fixture')

    let temp = tempname()
    call mkdir(temp . '/strings', 'p')
    call writefile(['MODULE stringsAlpha; BEGIN END stringsAlpha.'],
          \ temp . '/strings/stringsAlpha.obn')
    call writefile(['MODULE RootModule; BEGIN END RootModule.'],
          \ temp . '/RootModule.mod')
    call writefile(['MODULE Upper; BEGIN END Upper.'],
          \ temp . '/Upper.ob2')
    let saved = $OBNC_IMPORT_PATH
    try
      let $OBNC_IMPORT_PATH = temp
      call s:Equal(fnamemodify(oberon#index#FindModule('stringsAlpha'), ':t'),
            \ 'stringsAlpha.obn', 'library subdirectory search')
      call s:Equal(fnamemodify(oberon#index#FindModule('RootModule'), ':t'),
            \ 'RootModule.mod', 'Mod extension search')
      call s:Equal(fnamemodify(oberon#index#FindModule('Upper'), ':t'),
            \ 'Upper.ob2', 'ob2 extension search')
    finally
      let $OBNC_IMPORT_PATH = saved
    endtry
  finally
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestHighlight() abort
  call s:Fixture('LexFixture.obn')
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), 'oberonKeyword', 'keyword highlight')
  call s:Equal(synIDattr(synID(1, 1, 1), 'bold', 'cterm'), '1', 'keywords are bold')
  call s:Equal(synIDattr(synID(4, 3, 1), 'name'), '', 'non-keyword stays plain')
  call s:Equal(synIDattr(synID(5, 3, 1), 'name'), 'oberonComment', 'nested comment region')
  call s:Equal(synIDattr(synID(15, 1, 1), 'name'), 'oberonKeyword', 'keyword on final line')

  enew
  setfiletype oberon
  let dialect_words = ['ASSERT', 'WITH', 'LOOP', 'EXIT', 'EXTENSIBLE', 'LIMITED',
        \ 'INTEGER', 'ABS']
  call setline(1, dialect_words)
  for word_index in range(len(dialect_words))
    call s:Equal(synIDattr(synID(word_index + 1, 1, 1), 'name'), 'oberonKeyword',
          \ dialect_words[word_index] . ' keyword highlight')
  endfor

  enew
  setfiletype oberon
  let string_line = '  s := "text"; END;'
  call setline(1, [string_line, 'END.'])
  call s:Equal(synIDattr(synID(1, stridx(string_line, 'END') + 1, 1), 'name'),
        \ 'oberonKeyword', 'END after string is highlighted')
  call s:Equal(synIDattr(synID(2, 1, 1), 'name'), 'oberonKeyword',
        \ 'END after a string line is highlighted')
endfunction

function! TestFiletypeDetection() abort
  let temp = tempname() . '.mod'
  call writefile(['MODULE Demo; BEGIN END Demo.'], temp)
  execute 'edit ' . fnameescape(temp)
  call s:Equal(&filetype, 'oberon', '.mod detected as Oberon')
  call s:Equal(&omnifunc, 'oberon#completion#Complete', '.mod gets omnifunc')
  call s:Check(exists('b:oberon_dot_map'), '.mod gets dot completion map')
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), 'oberonKeyword', '.mod gets keyword highlight')
endfunction

function! TestCompletion() abort
  execute 'cd ' . fnameescape(s:root . '/test/fixtures')
  call s:Fixture('FixtureMain.obn')
  call s:Equal(oberon#index#ImportedModule(bufnr('%'), 'Alias'), 'FixtureMod',
        \ 'import alias resolves')
  call s:Equal(map(oberon#completion#Matches('Alias'), 'v:val.word'),
        \ ['ExportedConst', 'ExportedType', 'ExportedVar', 'ExportedProc'],
        \ 'only exported identifiers suggested')
  call s:Equal(oberon#completion#Matches('Unknown'), [], 'unknown qualifier has no matches')

  enew
  setfiletype oberon
  call setline(1, ['IMPORT Alias := FixtureMod;', 'Alias '])
  call cursor(2, 6)
  call s:Equal(oberon#completion#Dot(), ".\<C-X>\<C-O>", 'dot triggers completion')
  call setline(2, 'Alias')
  call cursor(2, 5)
  call feedkeys("A.\<Esc>", 'xt')
  call s:Check(getline(2) =~# '^Alias\.Exported', 'completion inserts export')

  enew
  setfiletype oberon
  call setline(1, ['IMPORT Alias := FixtureMod;', '(* Alias. *)'])
  call cursor(2, 11)
  call s:Equal(oberon#completion#Dot(), '.', 'dot stays literal in comment')
endfunction

function! TestTree() abort
  execute 'cd ' . fnameescape(s:root . '/test/fixtures')
  call s:Fixture('FixtureMain.obn')
  call oberon#tree#Open()
  let treewin = filter(getwininfo(), 'getbufvar(v:val.bufnr, "oberon_tree", 0)')[0].winid
  call s:Check(treewin > 0, 'tree opens in a window')
  call win_gotoid(treewin)
  let lines = getline(1, '$')
  call s:Equal(lines[0], 'FixtureMain (0)', 'module row')
  call s:Check(index(lines, '  CONST ExportedConst') >= 0, 'export row present')
  call s:Check(index(lines, '  Private (4)') >= 0, 'private group present')
  let procedure_line = index(lines, '  PROCEDURE ExportedProc') + 1
  call s:Check(procedure_line > 0, 'procedure row present')
  call s:Equal(lines[procedure_line],
        \ '    x : INTEGER', 'exported procedure parameter indent')
  call s:Equal(lines[procedure_line + 1],
        \ '    y : INTEGER', 'grouped parameter on separate line')
  call s:Equal(lines[procedure_line + 2],
        \ '    VAR buf : ARRAY OF CHAR', 'VAR parameter row')

  let fixture_line = index(lines, 'FixtureMod (4)')
  let private_line = index(lines, '  Private (4)', fixture_line) + 1
  call s:Check(foldclosed(private_line) >= 0, 'private group starts closed')
  call cursor(fixture_line + 1, 1)
  silent! normal! zo
  call cursor(private_line, 1)
  silent! normal! zo
  call s:Check(foldclosed(private_line) == -1, 'private group opens')
  call oberon#tree#Refresh()
  call cursor(index(getline(1, '$'), 'FixtureMod (4)') + 1, 1)
  silent! normal! zo
  call cursor(private_line, 1)
  call s:Check(foldclosed(private_line) == -1, 'refresh preserves open private group')

  let export_line = index(lines, '  CONST ExportedConst') + 1
  call cursor(export_line, 1)
  call oberon#tree#Activate()
  call s:Equal(fnamemodify(bufname('%'), ':t'), 'FixtureMod.obn', 'tree jump opens module')
  call s:Equal(line('.'), 4, 'tree jump lands on declaration')
  call win_gotoid(treewin)

  let parameter_line = index(getline(1, '$'), '    VAR buf : ARRAY OF CHAR') + 1
  call cursor(index(getline(1, '$'), 'FixtureMod (4)') + 1, 1)
  silent! normal! zo
  call cursor(parameter_line, 1)
  call oberon#tree#Activate()
  call s:Equal(line('.'), 20, 'tree parameter jump lands on source line')
  call s:Equal(col('.'), 44, 'tree parameter jump lands on identifier')
  call win_gotoid(treewin)
  call oberon#tree#Toggle()
  call s:Check(!oberon#tree#IsOpen(), 'tree toggle closes')
endfunction

function! s:MatchesItem(item, predicate) abort
  let candidate = a:item
  return eval(substitute(a:predicate, 'v:val', 'candidate', 'g'))
endfunction

function! s:GraphItem(predicate) abort
  for item in get(b:, 'oberon_graph_items', [])
    if s:MatchesItem(item, a:predicate)
      return item
    endif
  endfor
  return {}
endfunction

function! TestGraph() abort
  silent! only
  enew!
  for info in getbufinfo({'buflisted': 1})
    if info.bufnr != bufnr('%')
      execute 'silent! bwipeout! ' . info.bufnr
    endif
  endfor
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE Main; IMPORT A, Shared, Missing; BEGIN END Main.'], temp . '/Main.obn')
  call writefile(['MODULE A; IMPORT Shared, CycleX; BEGIN END A.'], temp . '/A.obn')
  call writefile(['MODULE B; IMPORT Shared; BEGIN END B.'], temp . '/B.obn')
  call writefile(['MODULE Shared; BEGIN END Shared.'], temp . '/Shared.obn')
  call writefile(['MODULE CycleX; IMPORT CycleY; BEGIN END CycleX.'], temp . '/CycleX.obn')
  call writefile(['MODULE CycleY; IMPORT CycleX; BEGIN END CycleY.'], temp . '/CycleY.obn')
  call writefile(['MODULE Island; BEGIN END Island.'], temp . '/Island.obn')

  let s:graph_win = 0
  let previous = getcwd()
  let previous_blocks = g:oberon_graph_max_blocks
  let previous_ascii = g:oberon_graph_ascii
  try
    execute 'cd ' . fnameescape(temp)
    OberonGraph
    call s:Check(oberon#graph#IsOpen(), 'graph opens in a window')
    let graphwin = filter(getwininfo(), 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
    call win_gotoid(graphwin)
    let lines = getline(1, '$')
    call s:Check(index(lines, '  [Island] (1 modules)') >= 0, 'graph overview has isolated page')
    call s:Check(index(lines, '  [B +4] (5 modules)') >= 0, 'graph overview groups weak component')
    call s:Check(index(lines, '  [External] (1 external)') >= 0, 'graph overview has external page')
    call s:Check(index(lines, '  B +4 ──> External  [External]') >= 0,
          \ 'graph overview has page portal')

    let main_page = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:" && v:val.page !=# "page:Island"')
    call s:Check(!empty(main_page), 'graph overview exposes main page')
    call cursor(main_page.line, get(main_page, 'col', 1))
    call oberon#graph#Activate()
    call s:Check(index(getline(1, '$'), 'Oberon Graph: B +4') >= 0, 'graph page opens')
    call s:Check(join(getline(1, '$'), "\n") =~# '──>' && join(getline(1, '$'), "\n") =~# 'Main.*A',
          \ 'graph page draws module arrows')
    call s:Check(index(getline(1, '$'), 'Connections:') >= 0 &&
          \ index(getline(1, '$'), '  Main ──> A') >= 0 &&
          \ index(getline(1, '$'), '  Main ──> <Missing>  [External]') >= 0,
          \ 'graph page lists internal and cross-page connections')
    call s:Check(join(getline(1, '$'), "\n") =~# 'Cycle {CycleX, CycleY}',
          \ 'graph page collapses SCC')

    let cycle_block = s:GraphItem('v:val.kind ==# "cycle"')
    call s:Check(!empty(cycle_block), 'graph page shows SCC block')
    call win_gotoid(graphwin)
    call cursor(cycle_block.line, get(cycle_block, 'col', 1))
    call oberon#graph#Activate()
    call s:Check(index(getline(1, '$'), 'Oberon Graph: Cycle {CycleX, CycleY}') >= 0,
          \ 'graph cycle page opens')
    call s:Check(index(getline(1, '$'), '  CycleX ──> CycleY') >= 0,
          \ 'graph cycle page lists internal edge')
    call oberon#graph#Back()
    call win_gotoid(graphwin)
    call s:Check(get(b:, 'oberon_graph_page', '') ==# 'page:A' &&
          \ join(getline(1, '$'), "\n") =~# '──>', 'graph back returns to page')
    call oberon#graph#Back()
    call win_gotoid(graphwin)
    call s:Check(index(getline(1, '$'), 'Pages:') >= 0, 'graph back returns to overview')

    let external_page = s:GraphItem('v:val.kind ==# "page" && v:val.page ==# "external"')
    call s:Check(!empty(external_page), 'graph overview exposes external page')
    call cursor(external_page.line, get(external_page, 'col', 1))
    call oberon#graph#Activate()
    call s:Check(index(getline(1, '$'), '  <Missing>') >= 0, 'external page lists unresolved module')
    let external_portal = s:GraphItem('v:val.kind ==# "portal"')
    call cursor(external_portal.line, get(external_portal, 'col', 1))
    call oberon#graph#Activate()
    call s:Check(get(b:, 'oberon_graph_page', '') !=# 'external', 'external portal follows importer')

    call oberon#graph#Open()
    call win_gotoid(graphwin)
    let main_page = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:" && v:val.page !=# "page:Island"')
    call cursor(main_page.line, get(main_page, 'col', 1))
    call oberon#graph#Activate()
    let main_block = s:GraphItem('v:val.kind ==# "module" && v:val.module ==# "Main"')
    call s:Check(!empty(main_block), 'graph page has module block')
    call cursor(main_block.line, get(main_block, 'col', 1))
    call oberon#graph#Activate()
    call s:Equal(fnamemodify(bufname('%'), ':t'), 'Main.obn', 'graph jump opens module')
    call s:Check(oberon#graph#IsOpen(), 'graph stays open after module jump')

    call oberon#graph#Open()
    call win_gotoid(graphwin)
    let main_page = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:" && v:val.page !=# "page:Island"')
    call cursor(main_page.line, get(main_page, 'col', 1))
    call oberon#graph#Activate()
    let main_block = s:GraphItem('v:val.kind ==# "module" && v:val.module ==# "Main"')
    call s:Check(getline(main_block.line + 1) =~# 'Main', 'graph module name is inside block')
    call cursor(main_block.line + 1, stridx(getline(main_block.line + 1), 'Main') + 1)
    call oberon#graph#Activate()
    call s:Equal(fnamemodify(bufname('%'), ':t'), 'Main.obn',
          \ 'graph enter on module name opens module')
    call s:Check(oberon#graph#IsOpen(), 'graph stays open after module name jump')

    let g:oberon_graph_max_blocks = 2
    call oberon#graph#Open()
    call win_gotoid(graphwin)
    let main_page = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:" && v:val.page !=# "page:Island"')
    call cursor(main_page.line, get(main_page, 'col', 1))
    call oberon#graph#Activate()
    call oberon#graph#Refresh()
    call s:Check(join(getline(1, '$'), "\n") =~# 'Level 1 (2)',
          \ 'graph collapses oversized page by levels')
    call s:Check(join(getline(1, '$'), "\n") =~# '──>',
          \ 'collapsed graph page draws group arrows')
    let level_group = s:GraphItem('v:val.kind ==# "group" && v:val.label =~# "^Level 1"')
    call cursor(level_group.line, get(level_group, 'col', 1))
    call oberon#graph#Activate()
    call s:Check(join(getline(1, '$'), "\n") =~# '│ A' && join(getline(1, '$'), "\n") =~# '│ B',
          \ 'graph opens oversized level group')
    call oberon#graph#Back()
    call win_gotoid(graphwin)

    let g:oberon_graph_max_blocks = previous_blocks
    let g:oberon_graph_ascii = 1
    call oberon#graph#Refresh()
    call s:Check(index(getline(1, '$'), '┌') < 0, 'graph ascii mode avoids unicode borders')
    call s:Check(join(getline(1, '$'), "\n") =~# '+', 'graph ascii mode draws borders')
    call s:Check(join(getline(1, '$'), "\n") =~# '->', 'graph ascii mode draws arrows')
    call s:Check(join(getline(1, '$'), "\n") !~# '─\|│\|┌\|┐\|└\|┘',
          \ 'graph ascii mode avoids unicode drawing characters')
    let g:oberon_graph_ascii = previous_ascii
    call oberon#graph#Refresh()

    execute 'edit ' . fnameescape(temp . '/A.obn')
    setfiletype oberon
    OberonGraphHere
    call s:Equal(get(b:, 'oberon_graph_page', ''), 'here:A', 'graph here targets current module')
    call s:Check(index(getline(1, '$'), 'Oberon Graph: Here: A (2 hops)') >= 0,
          \ 'graph here shows depth title')
    call s:Check(join(getline(1, '$'), "\n") =~# '│ Main' && join(getline(1, '$'), "\n") =~# '│ Shared',
          \ 'graph here includes consumers and dependencies')
    call s:Check(join(getline(1, '$'), "\n") =~# '──>',
          \ 'graph here draws module arrows')

    let shared_block = s:GraphItem('v:val.kind ==# "module" && v:val.module ==# "Shared"')
    call cursor(shared_block.line + 1, stridx(getline(shared_block.line + 1), 'Shared') + 1)
    call oberon#graph#Activate()
    call s:Equal(fnamemodify(bufname('%'), ':t'), 'Shared.obn',
          \ 'graph here enter on module name opens module')
    call s:Check(oberon#graph#IsOpen(), 'graph here stays open after module name jump')

    let graphwin = filter(getwininfo(), 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
    call win_gotoid(graphwin)
    close
    call s:Check(!oberon#graph#IsOpen(), 'graph closes with its window')
  finally
    let g:oberon_graph_max_blocks = previous_blocks
    let g:oberon_graph_ascii = previous_ascii
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestCommentToggle() abort
  enew
  setfiletype oberon
  call setline(1, [
        \ 'PROCEDURE Demo;',
        \ '  x := 1;',
        \ '',
        \ 'BEGIN',
        \ '  x := 2',
        \ 'END Demo;'])

  call cursor(2, 1)
  call oberon#comment#Toggle()
  call s:Equal(getline(2), '  (* x := 1; *)', 'single line comment')
  call oberon#comment#Toggle()
  call s:Equal(getline(2), '  x := 1;', 'single line uncomment')

  call oberon#comment#Toggle(2, 5)
  call s:Equal(getline(2), '  (* x := 1;', 'multiline comment opens at first line')
  call s:Equal(getline(5), '  x := 2 *)', 'multiline comment closes at last line')
  call s:Equal(getline(3), '', 'multiline comment preserves empty line')
  call oberon#comment#Toggle(2, 5)
  call s:Equal(getline(2), '  x := 1;', 'multiline comment restores first line')
  call s:Equal(getline(5), '  x := 2', 'multiline comment restores last line')
  call oberon#comment#Toggle(2, 5)
  call oberon#comment#Toggle(2, 5)
  call s:Equal(getline(2), '  x := 1;', 'repeated toggle restores multiline first line')
  call s:Equal(getline(5), '  x := 2', 'repeated toggle restores multiline last line')

  call setline(1, ['  (* nested (* inner *) comment *)'])
  call cursor(1, 1)
  call oberon#comment#Toggle(1, 1)
  call s:Equal(getline(1), '  nested (* inner *) comment', 'nested comment removes only outer pair')

  call setline(1, '  s := "*)";')
  call cursor(1, 1)
  call oberon#comment#Toggle(1, 1)
  call s:Equal(getline(1), '  (* s := "*)"; *)', 'string containing close marker is commented')

  call setline(1, ['  x := 1;', '  (* y := 2; *)'])
  call oberon#comment#Toggle(1, 2)
  call s:Equal(getline(1), '  (* x := 1;', 'mixed range wraps first line')
  call s:Equal(getline(2), '  (* y := 2; *) *)', 'mixed range wraps existing comment')

  call setline(1, ['', '   ', ''])
  call oberon#comment#Toggle(1, 3)
  call s:Equal(getline(1, 3), ['', '   ', ''], 'blank range is unchanged')

  call setline(1, ['  a := 1;', '  b := 2;'])
  execute '1,2OberonCommentToggle'
  call s:Equal(getline(1), '  (* a := 1;', 'command comments range first line')
  call s:Equal(getline(2), '  b := 2; *)', 'command comments range last line')
  execute '1,2OberonCommentToggle'
  call s:Equal(getline(1), '  a := 1;', 'command uncomments range first line')
  call s:Equal(getline(2), '  b := 2;', 'command uncomments range last line')

  enew
  setfiletype text
  call setline(1, 'plain text')
  call cursor(1, 1)
  call oberon#comment#Toggle()
  call s:Equal(getline(1), 'plain text', 'non-Oberon buffer is unchanged')
endfunction

function! TestArchitectValidation() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  let previous = getcwd()
  let previous_confirm = get(g:, 'oberon_test_confirm', -1)
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_test_confirm = 1
    for sketch in [
          \ ['MODULE A;', 'A --> A'],
          \ ['MODULE A;', 'A --> B', 'B --> A'],
          \ ['A --> BEGIN'],
          \ ['not a connection'],
          \ ['']]
      enew!
      call setline(1, sketch)
      let command = 'OberonArchitect'
      let output = execute(command)
      call s:Check(output =~# 'Oberon architect:', 'architect rejects invalid sketch ' . string(sketch))
      call s:Check(empty(readdir(temp)), 'architect leaves files untouched for invalid sketch')
    endfor
  finally
    if previous_confirm == -1
      unlet! g:oberon_test_confirm
    else
      let g:oberon_test_confirm = previous_confirm
    endif
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestArchitectPreviewAndCreate() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  let previous = getcwd()
  let previous_confirm = get(g:, 'oberon_test_confirm', -1)
  let previous_ascii = g:oberon_graph_ascii
  try
    execute 'cd ' . fnameescape(temp)
    enew!
    call setline(1, [
          \ 'Connections:',
          \ '  MyMod --> Base',
          \ '  OtherMod --> Base',
          \ '  Prog --> Zeta',
          \ '  Prog --> MyMod',
          \ '  Prog --> Alpha'])
    let g:oberon_test_confirm = 1
    execute '2,6OberonArchitect'
    let files = sort(readdir(temp))
    call s:Equal(files, ['Alpha.mod', 'Base.mod', 'MyMod.mod', 'OtherMod.mod',
          \ 'Prog.mod', 'Zeta.mod'],
          \ 'architect creates every missing module')
    call s:Equal(readfile(temp . '/Base.mod'), [
          \ 'MODULE Base;', '', 'BEGIN', 'END Base.'], 'architect creates a leaf module')
    call s:Equal(readfile(temp . '/MyMod.mod'), [
          \ 'MODULE MyMod;', '', 'IMPORT Base;', '', 'BEGIN', 'END MyMod.'],
          \ 'architect adds sorted import clause')
    call s:Equal(readfile(temp . '/Prog.mod'), [
          \ 'MODULE Prog;', '', 'IMPORT Alpha, MyMod, Zeta;', '', 'BEGIN',
          \ 'END Prog.'], 'architect sorts imports of every dependent')

    call writefile(['MODULE Existing;'], temp . '/Existing.obn')
    call writefile(['MODULE Base; (* keep *)', 'END Base.'], temp . '/Base.mod')
    enew!
    call setline(1, ['Existing --> Base'])
    execute 'OberonArchitect'
    call s:Check(filereadable(temp . '/Existing.obn'), 'architect detects existing obn module')
    call s:Check(!filereadable(temp . '/Existing.mod'), 'architect does not duplicate existing obn module')
    call s:Equal(readfile(temp . '/Base.mod'), [
          \ 'MODULE Base; (* keep *)', 'END Base.'], 'architect never overwrites existing files')

    call delete(temp . '/Prog.mod')
    for extension in ['.ob2', '.Mod']
      call delete(temp . '/Prog' . extension)
      call writefile(['MODULE Prog;'], temp . '/Prog' . extension)
      enew!
      call setline(1, ['Prog --> Base'])
      execute 'OberonArchitect'
      call s:Check(!filereadable(temp . '/Prog.mod'),
            \ 'architect skips existing ' . extension . ' module')
      call delete(temp . '/Prog' . extension)
    endfor

    let g:oberon_test_confirm = 0
    enew!
    call setline(1, ['Declined --> Base'])
    let before = sort(readdir(temp))
    execute 'OberonArchitect'
    call s:Equal(sort(readdir(temp)), before, 'architect decline creates no files')
    call s:Check(len(getwininfo()) == 1, 'architect closes preview after decline')

    call writefile(['MODULE ExistingProject; END ExistingProject.'],
          \ temp . '/ExistingProject.obn')
    execute 'edit ' . fnameescape(temp . '/ExistingProject.obn')
    setfiletype oberon
    OberonGraph
    let regular_graphwin = filter(getwininfo(),
          \ 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
    call win_gotoid(regular_graphwin)
    execute 'botright new'
    let sourcewin = win_getid()
    call setline(1, ['NewProject --> ExistingProject'])
    let g:oberon_test_confirm = 1
    execute 'OberonArchitect'
    call s:Check(win_id2win(regular_graphwin) > 0,
          \ 'architect preview does not replace an open graph')
    call s:Check(filereadable(temp . '/NewProject.mod'),
          \ 'architect works while the regular graph is open')
    call s:Check(bufname('%') ==# '' && win_getid() == sourcewin,
          \ 'architect closes only its preview with a regular graph open')

    let g:oberon_graph_ascii = 1
    let previewwin = oberon#graph#PreviewArchitecture(
          \ ['Base', 'MyMod'], [{'source': 'MyMod', 'target': 'Base'}])
    call win_gotoid(previewwin)
    let diagram = join(getline(1, '$'), "\n")
    call s:Check(diagram =~# 'Oberon Architect: Architecture', 'architect preview uses temporary graph title')
    call s:Check(diagram =~# 'MyMod' && diagram =~# 'Base' && diagram =~# '->',
          \ 'architect preview draws modules and dependency arrows')
    call s:Check(diagram !~# '─\|│\|┌\|┐\|└\|┘', 'architect preview honors ascii setting')
    let before_preview = len(getwininfo())
    call oberon#graph#ClosePreview(previewwin)
    call s:Check(len(getwininfo()) < before_preview, 'architect preview window closes cleanly')
  finally
    let g:oberon_graph_ascii = previous_ascii
    if previous_confirm == -1
      unlet! g:oberon_test_confirm
    else
      let g:oberon_test_confirm = previous_confirm
    endif
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestToggles() abort
  call s:Fixture('FixtureMain.obn')
  let before = exists('b:oberon_dot_map')
  call oberon#setup#ToggleCompletion()
  call s:Check(before && !exists('b:oberon_dot_map'), 'completion toggle disables dot map')
  call oberon#setup#ToggleCompletion()
  call s:Check(exists('b:oberon_dot_map'), 'completion toggle restores dot map')

  let before_hl = synIDattr(synID(1, 1, 1), 'name')
  call oberon#setup#ToggleHighlight()
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), '', 'highlight toggle disables keywords')
  call oberon#setup#ToggleHighlight()
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), before_hl, 'highlight toggle restores keywords')

  call s:Fixture('LexFixture.obn')
  let hidden = bufnr('%')
  execute 'edit ' . fnameescape(s:root . '/test/fixtures/FixtureMain.obn')
  call oberon#setup#ToggleHighlight()
  call s:Equal(getbufvar(hidden, '&syntax'), 'oberon', 'hidden buffer keeps syntax file')
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), '', 'visible buffer hides keywords')
  execute 'buffer ' . hidden
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), '', 'hidden buffer hides keywords when shown')
  call oberon#setup#ToggleHighlight()
  call s:Equal(synIDattr(synID(1, 1, 1), 'name'), 'oberonKeyword', 'hidden buffer restores keywords')
endfunction

call TestParser()
call TestPartialParser()
call TestDiscovery()
call TestHighlight()
call TestFiletypeDetection()
call TestCompletion()
call TestTree()
call TestGraph()
call TestGraphLongEdges()
call TestGraphSharedTrunks()
call TestGraphDirectVerticalEdges()
call TestToggles()
call TestCommentToggle()
call TestArchitectValidation()
call TestArchitectPreviewAndCreate()

if empty(s:failures)
  call writefile(['OK: ' . s:checks . ' checks passed'], '/dev/stdout')
  qall!
endif

for failure in s:failures
  echomsg 'FAIL: ' . failure
endfor
cquit!
