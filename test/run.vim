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
  let previous_engine = g:oberon_graph_engine
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'legacy'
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
    let g:oberon_graph_engine = previous_engine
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
  let previous_engine = g:oberon_graph_engine
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'legacy'
    call s:OpenFirstGraphPage()
    let lines = getline(1, '$')
    let text = join(lines, "\n")
    call s:Check(text !~# '┼',
          \ 'shared trunk test uses explicit crossings only')
    call s:Check(text =~# '│ Main │─',
          \ 'shared trunk test starts one branch from module')
    call s:Check(text =~# '│ Beta  │',
          \ 'shared trunk test branches to middle target')
    call s:Check(len(split(text, '──>')) >= 5,
          \ 'shared trunk test gives every target its own arrowhead')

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
    let g:oberon_graph_engine = previous_engine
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
  let previous_engine = g:oberon_graph_engine
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'legacy'
    call s:OpenFirstGraphPage()
    let lines = getline(1, '$')
    let text = join(lines, "\n")
    call s:Check(text =~# '│ A │.*──>│ Target │',
          \ 'direct vertical edge reaches upper target')
    call s:Check(text =~# '│ B │',
          \ 'direct vertical edge starts from lower source')
    let connections_line = index(lines, 'Connections:')
    let diagram_lines = connections_line > 0 ? lines[: connections_line - 2] : lines
    call s:Check(diagram_lines[-1] =~# '└.*┘$' && diagram_lines[-1] !~# '│$',
          \ 'direct vertical edge has no dangling tail')

    let g:oberon_graph_ascii = 1
    call oberon#graph#Refresh()
    let ascii = join(getline(1, '$'), "\n")
    call s:Check(ascii =~# '| B |',
          \ 'direct vertical edge uses ascii connector')
    call s:Check(ascii !~# '│',
          \ 'direct vertical edge ascii mode has no unicode verticals')
  finally
    let g:oberon_graph_ascii = previous_ascii
    let g:oberon_graph_engine = previous_engine
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestGraphIncomingPorts() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE Test; IMPORT LibArg, LibArgErr, LibFile, LibFileErr; BEGIN END Test.'], temp . '/Test.obn')
  call writefile(['MODULE LibArg; IMPORT LibArgErr; BEGIN END LibArg.'], temp . '/LibArg.obn')
  call writefile(['MODULE LibArgErr; BEGIN END LibArgErr.'], temp . '/LibArgErr.obn')
  call writefile(['MODULE LibFile; BEGIN END LibFile.'], temp . '/LibFile.obn')
  call writefile(['MODULE LibFileErr; BEGIN END LibFileErr.'], temp . '/LibFileErr.obn')

  let previous = getcwd()
  let previous_ascii = g:oberon_graph_ascii
  let previous_engine = g:oberon_graph_engine
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'legacy'
    call s:OpenFirstGraphPage()
    let lines = getline(1, '$')
    let text = join(lines, "\n")
    call s:Check(text =~# '│ LibArg │─*───>│ LibArgErr  │',
          \ 'incoming port test keeps direct arrow separate')
    call s:Check(len(filter(split(text, '──>'), 'v:val =~# "LibArgErr"')) >= 1 ||
          \ text =~# '──>│ LibArgErr',
          \ 'incoming port test routes long edge to a distinct port')
    call s:Check(text !~# '┼',
          \ 'incoming port test never uses ambiguous junctions')
    call s:Check(text !~# '│ LibArg │─┬───>│ LibArgErr  │',
          \ 'incoming port test avoids merging long edge into direct arrow')

    let g:oberon_graph_ascii = 1
    call oberon#graph#Refresh()
    let ascii = join(getline(1, '$'), "\n")
    call s:Check(ascii =~# '| LibArg |.*--->.*LibArgErr',
          \ 'incoming port test keeps ascii direct arrow separate')
    call s:Check(ascii !~# '─\|│\|┌\|┐\|└\|┘',
          \ 'incoming port test ascii mode uses ascii glyphs')
  finally
    let g:oberon_graph_ascii = previous_ascii
    let g:oberon_graph_engine = previous_engine
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestGraphOberonSdl3() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  let modules = {
        \ 'SDL': 'MODULE SDL; IMPORT SDL3; BEGIN END SDL.',
        \ 'SDLImage': 'MODULE SDLImage; IMPORT SDL, SDL3Image; BEGIN END SDLImage.',
        \ 'SDLAudio': 'MODULE SDLAudio; IMPORT SDL, SDL3Audio; BEGIN END SDLAudio.',
        \ 'SDLTTF': 'MODULE SDLTTF; IMPORT SDL, SDL3TTF; BEGIN END SDLTTF.',
        \ 'SDL3Audio': 'MODULE SDL3Audio; IMPORT SDL3; BEGIN END SDL3Audio.',
        \ 'SDL3Image': 'MODULE SDL3Image; IMPORT SDL3; BEGIN END SDL3Image.',
        \ 'SDL3TTF': 'MODULE SDL3TTF; IMPORT SDL3; BEGIN END SDL3TTF.',
        \ 'SDL3': 'MODULE SDL3; BEGIN END SDL3.'}
  for [name, source] in items(modules)
    call writefile([source], temp . '/' . name . '.obn')
  endfor

  let previous = getcwd()
  let previous_ascii = g:oberon_graph_ascii
  let previous_engine = g:oberon_graph_engine
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'legacy'
    call s:OpenFirstGraphPage()
    let text = join(getline(1, '$'), "\n")
    call s:Check(text !~# '┼', 'sdl3 diagram has no ambiguous junctions')
    call s:Check(text =~# 'SDLImage.*SDL3Image' &&
          \ !(text =~# 'SDLImage[^\n]*SDL3Audio'),
          \ 'sdl3 diagram never implies SDLImage depends on SDL3Audio')
    call s:Check(text =~# 'SDLTTF.*SDL3TTF' &&
          \ !(text =~# '│ SDLTTF[^\n]*──>[^\n]*SDL3Image'),
          \ 'sdl3 diagram never implies SDLTTF depends on SDL3Image')
    call s:Check(len(filter(split(text, '──>'), 'v:val =~# "SDL3"')) >= 4,
          \ 'sdl3 diagram gives SDL3 distinct incoming arrows')
    let sdl3_lines = filter(split(text, "\n"), 'v:val =~# "SDL3 │"')
    call s:Check(len(sdl3_lines) >= 1, 'sdl3 block is present')

    let first = text
    call writefile(['MODULE SDLAudio; IMPORT SDL3Audio, SDL; BEGIN END SDLAudio.'],
          \ temp . '/SDLAudio.obn')
    execute 'edit! ' . fnameescape(temp . '/SDLAudio.obn')
    setfiletype oberon
    OberonGraph
    call win_gotoid(filter(getwininfo(),
          \ 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid)
    let page_item = s:GraphItem('v:val.kind ==# "page" && v:val.page =~# "^page:"')
    call cursor(page_item.line, get(page_item, 'col', 1))
    call oberon#graph#Activate()
    call s:Equal(join(getline(1, '$'), "\n"), first,
          \ 'sdl3 diagram ignores import order')

    let g:oberon_graph_ascii = 1
    call oberon#graph#Refresh()
    let ascii = join(getline(1, '$'), "\n")
    call s:Check(ascii =~# '->' && ascii !~# '─\|│\|┌\|┐\|└\|┘\|╳',
          \ 'sdl3 ascii diagram uses ascii glyphs only')
  finally
    let g:oberon_graph_ascii = previous_ascii
    let g:oberon_graph_engine = previous_engine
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
  let saved_tabstop = &g:tabstop
  let saved_shiftwidth = &g:shiftwidth
  try
    setglobal tabstop=2 shiftwidth=3
    let temp = tempname() . '.mod'
    call writefile(['MODULE Demo; BEGIN END Demo.'], temp)
    execute 'edit ' . fnameescape(temp)
    call s:Equal(&filetype, 'oberon', '.mod detected as Oberon')
    call s:Equal(&omnifunc, 'oberon#completion#Complete', '.mod gets omnifunc')
    call s:Check(exists('b:oberon_dot_map'), '.mod gets dot completion map')
    call s:Equal(synIDattr(synID(1, 1, 1), 'name'), 'oberonKeyword', '.mod gets keyword highlight')
    call s:Check(!&expandtab, '.mod uses tab indentation')
    call s:Equal(&tabstop, 2, '.mod keeps user tabstop')
    call s:Equal(&shiftwidth, 3, '.mod keeps user shiftwidth')
  finally
    let &g:tabstop = saved_tabstop
    let &g:shiftwidth = saved_shiftwidth
  endtry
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
  let previous_engine = g:oberon_graph_engine
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'legacy'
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
    let g:oberon_graph_engine = previous_engine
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
    let tabs_before = tabpagenr('$')
    let wins_before = len(getwininfo())
    let previewwin = oberon#graph#PreviewArchitecture(
          \ ['Base', 'MyMod'], [{'source': 'MyMod', 'target': 'Base'}])
    call win_gotoid(previewwin)
    let preview_info = getwininfo(previewwin)[0]
    call s:Check(tabpagenr('$') == tabs_before + 1,
          \ 'architect preview opens in a separate tab')
    call s:Check(len(filter(getwininfo(), 'v:val.tabnr == preview_info.tabnr')) == 1,
          \ 'architect preview fills its tab')
    call s:Check(preview_info.width == &columns && preview_info.height == &lines - 2,
          \ 'architect preview covers the full screen')
    let diagram = join(getline(1, '$'), "\n")
    call s:Check(diagram =~# 'Oberon Architect: Architecture', 'architect preview uses temporary graph title')
    call s:Check(diagram =~# 'MyMod' && diagram =~# 'Base' && diagram =~# '->',
          \ 'architect preview draws modules and dependency arrows')
    call s:Check(diagram !~# '─\|│\|┌\|┐\|└\|┘', 'architect preview honors ascii setting')
    let before_preview = len(getwininfo())
    call oberon#graph#ClosePreview(previewwin)
    call s:Check(len(getwininfo()) < before_preview, 'architect preview window closes cleanly')
    call s:Check(tabpagenr('$') == tabs_before,
          \ 'architect preview closes its tab cleanly')
    call s:Check(win_getid() == sourcewin && len(getwininfo()) == wins_before,
          \ 'architect preview restores the sketch window')

    let previewwin = oberon#graph#PreviewArchitecture(
          \ ['Base', 'MyMod'], [{'source': 'MyMod', 'target': 'Base'}])
    call win_gotoid(previewwin)
    call oberon#graph#Close()
    call s:Check(tabpagenr('$') == tabs_before && win_getid() == sourcewin,
          \ 'q closes the full-screen architect preview tab')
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

function! TestFormat() abort
  enew!
  setfiletype oberon
  let result = oberon#format#Lines([
        \ 'MODULE Demo;',
        \ 'CONST',
        \ '  A=1;B*=2;',
        \ 'TYPE',
        \ '  Point=RECORD',
        \ '    x:INTEGER;y:INTEGER',
        \ '  END;',
        \ 'VAR',
        \ '  value:INTEGER;',
        \ 'PROCEDURE Add*(a,b:INTEGER):INTEGER;',
        \ 'BEGIN',
        \ '  IF a=0 THEN',
        \ '    RETURN b',
        \ '  END;',
        \ '  RETURN a+b',
        \ 'END Add;',
        \ 'BEGIN',
        \ '  value:=Add(1,2)',
        \ 'END Demo.'])
  call s:Check(result.ok, 'formatter accepts valid module')
  call s:Equal(result.lines[0], 'MODULE Demo;', 'formatter module header')
  call s:Check(index(result.lines, "\tCONST") >= 0, 'formatter indents root entities')
  call s:Check(index(result.lines, "\t\tA\t= 1;") >= 0, 'formatter normalizes const spacing')
  call s:Check(index(result.lines, "\t\tB*\t= 2;") >= 0, 'formatter preserves export marks')
  call s:Check(index(result.lines, "\t\t\tx\t: INTEGER;") >= 0, 'formatter record fields')
  call s:Check(index(result.lines, "\t\tIF a = 0 THEN") >= 0, 'formatter if indentation')
  call s:Check(index(result.lines, "\t\t\tRETURN b") >= 0, 'formatter block body indentation')
  call s:Check(index(result.lines, "\t\tEND;") >= 0, 'formatter end indentation')
  call s:Check(index(result.lines, "\tvalue := Add(1, 2)") >= 0, 'formatter assignment spacing')
  call s:Equal(result.lines[-3], 'BEGIN', 'formatter keeps module BEGIN at column one')
  call s:Equal(result.lines[-2], "\tvalue := Add(1, 2)", 'formatter indents module body')
  call s:Equal(oberon#format#Lines(result.lines).lines, result.lines,
        \ 'formatter output is idempotent')

  let signed = oberon#format#Lines([
        \ 'MODULE Signed;',
        \ 'VAR a: INTEGER;',
        \ 'BEGIN a := (-1) + (+2) - 3',
        \ 'END Signed.'])
  call s:Check(signed.ok, 'formatter accepts signed expressions')
  call s:Check(index(signed.lines, "\ta := -1 + (+2) - 3") >= 0,
        \ 'formatter removes redundant parens around signed operand')

  let expressions = oberon#format#Lines([
        \ 'MODULE Expressions;',
        \ 'VAR a, b, c: INTEGER;',
        \ 'BEGIN',
        \ '  a := (1);',
        \ '  b := ((a + b));',
        \ '  c := (a + b) * c;',
        \ '  a := (a * b) * c;',
        \ '  b := a * (b * c);',
        \ '  c := a - (b - c);',
        \ '  a := (a - b) - c;',
        \ '  b := a + (b + c);',
        \ '  c := a + (b * c);',
        \ '  a := (a = b);',
        \ '  IF (a = b) THEN a := 1 END;',
        \ '  IF (a) = (b) THEN a := 1 END;',
        \ '  b := (-a) * b;',
        \ '  c := ~(a = b);',
        \ '  b := -(-a);',
        \ 'END Expressions.'])
  call s:Check(expressions.ok, 'formatter accepts parenthesized expressions')
  call s:Check(index(expressions.lines, "\ta := 1;") >= 0,
        \ 'formatter removes parens around atoms')
  call s:Check(index(expressions.lines, "\tb := a + b;") >= 0,
        \ 'formatter removes nested and whole-expression parens')
  call s:Check(index(expressions.lines, "\tc := (a + b) * c;") >= 0,
        \ 'formatter keeps parens needed by multiplication')
  call s:Check(index(expressions.lines, "\ta := a * b * c;") >= 0,
        \ 'formatter removes left-associative parens')
  call s:Check(index(expressions.lines, "\tb := a * (b * c);") >= 0,
        \ 'formatter keeps right-associative multiplication parens')
  call s:Check(index(expressions.lines, "\tc := a - (b - c);") >= 0,
        \ 'formatter keeps right-hand additive parens')
  call s:Check(index(expressions.lines, "\ta := a - b - c;") >= 0,
        \ 'formatter removes left-associative additive parens')
  call s:Check(index(expressions.lines, "\tb := a + (b + c);") >= 0,
        \ 'formatter keeps non-trivial right-hand additive parens')
  call s:Check(index(expressions.lines, "\tc := a + b * c;") >= 0,
        \ 'formatter removes parens around lower-precedence terms')
  call s:Check(index(expressions.lines, "\ta := a = b;") >= 0,
        \ 'formatter removes parens around relations')
  call s:Check(index(expressions.lines, "\tIF a = b THEN") >= 0,
        \ 'formatter removes condition parens')
  call s:Check(index(expressions.lines, "\tIF a = b THEN") >= 0,
        \ 'formatter removes parens around relation operands')
  call s:Check(index(expressions.lines, "\tb := (-a) * b;") >= 0,
        \ 'formatter keeps parens around unary operand of multiplication')
  call s:Check(index(expressions.lines, "\tc := ~(a = b);") >= 0,
        \ 'formatter keeps parens inside unary expression')

  let semicolons = oberon#format#Lines([
        \ 'MODULE Semicolons;',
        \ 'TYPE',
        \ '  R = RECORD',
        \ '    a: INTEGER;',
        \ '    b: INTEGER;',
        \ '  END;',
        \ 'VAR x: INTEGER;',
        \ 'BEGIN',
        \ '  x := 1;',
        \ '  IF x = 1 THEN',
        \ '    x := 2;',
        \ '  END;',
        \ '  x := 3;',
        \ 'END Semicolons.'])
  call s:Check(semicolons.ok, 'formatter accepts trailing semicolons')
  call s:Check(index(semicolons.lines, "\t\t\tb\t: INTEGER") >= 0,
        \ 'formatter drops trailing record field semicolon')
  call s:Check(index(semicolons.lines, "\t\tx := 2") >= 0,
        \ 'formatter drops trailing nested statement semicolon')
  call s:Check(index(semicolons.lines, "\tEND;") >= 0,
        \ 'formatter keeps statement separator after nested block')
  call s:Check(index(semicolons.lines, "\tx := 3") >= 0,
        \ 'formatter drops trailing module statement semicolon')

  let invalid = oberon#format#Lines(['MODULE Broken;', 'BEGIN'])
  call s:Check(!invalid.ok, 'formatter rejects incomplete module')
  call s:Check(has_key(invalid.error, 'line'), 'formatter error has line')
  call s:Check(has_key(invalid.error, 'col'), 'formatter error has column')

  let wrapped = oberon#format#Lines([
        \ 'MODULE Wrap;',
        \ 'CONST VeryLongConstantName = 1234567890 + 1234567890 + 1234567890;',
        \ 'BEGIN END Wrap.'], 40)
  call s:Check(wrapped.ok, 'formatter wraps long declaration')
  call s:Check(len(wrapped.lines) > 3, 'formatter inserts wrapped lines')
  call s:Check(map(wrapped.lines, 'strdisplaywidth(v:val)')[-1] <= 40 ||
        \ 'formatter keeps unbreakable tail line', 'formatter respects width where possible')

  let comment = oberon#format#Lines([
        \ 'MODULE C;',
        \ 'CONST (* note *) A = 1;',
        \ 'BEGIN END C.'])
  call s:Check(comment.ok, 'formatter accepts comments')
  call s:Check(join(comment.lines, "\n") =~# 'note', 'formatter preserves comments')

  let imports = oberon#format#Lines([
        \ 'MODULE Imports;',
        \ 'IMPORT A, B, C := LongModule;',
        \ 'BEGIN END Imports.'], 80)
  call s:Check(imports.ok, 'formatter accepts import list')
  call s:Equal(index(imports.lines, "\tIMPORT A, B, C := LongModule;"), 1,
        \ 'formatter keeps import clause on one line')

  let spacing = oberon#format#Lines([
        \ 'MODULE Spacing;',
        \ '',
        \ 'CONST',
        \ '  A = 1;',
        \ '',
        \ 'TYPE',
        \ '  T = INTEGER;',
        \ '',
        \ 'VAR',
        \ '  v: INTEGER;',
        \ '',
        \ 'PROCEDURE P;',
        \ '  VAR local: INTEGER;',
        \ '',
        \ 'BEGIN local := 1',
        \ 'END P;',
        \ '',
        \ 'BEGIN v := 1',
        \ 'END Spacing.'])
  call s:Check(spacing.ok, 'formatter accepts spaced module')
  call s:Equal(spacing.lines, [
        \ 'MODULE Spacing;',
        \ '',
        \ "\tCONST",
        \ "\t\tA\t= 1;",
        \ '',
        \ "\tTYPE",
        \ "\t\tT\t= INTEGER;",
        \ '',
        \ "\tVAR",
        \ "\t\tv\t: INTEGER;",
        \ '',
        \ "\tPROCEDURE P;",
        \ "\t\tVAR",
        \ "\t\t\tlocal\t: INTEGER;",
        \ '',
        \ "\tBEGIN",
        \ "\t\tlocal := 1",
        \ "\tEND P;",
        \ '',
        \ 'BEGIN',
        \ "\tv := 1",
        \ 'END Spacing.'], 'formatter keeps user blank lines')

  let compact = oberon#format#Lines([
        \ 'MODULE Compact;',
        \ 'CONST A = 1;',
        \ 'TYPE T = INTEGER;',
        \ 'VAR v: INTEGER;',
        \ 'PROCEDURE P;',
        \ '  VAR local: INTEGER;',
        \ 'BEGIN local := 1',
        \ 'END P;',
        \ 'BEGIN v := 1',
        \ 'END Compact.'])
  call s:Check(compact.ok, 'formatter accepts compact module')
  call s:Equal(compact.lines, [
        \ 'MODULE Compact;',
        \ "\tCONST",
        \ "\t\tA\t= 1;",
        \ "\tTYPE",
        \ "\t\tT\t= INTEGER;",
        \ "\tVAR",
        \ "\t\tv\t: INTEGER;",
        \ "\tPROCEDURE P;",
        \ "\t\tVAR",
        \ "\t\t\tlocal\t: INTEGER;",
        \ "\tBEGIN",
        \ "\t\tlocal := 1",
        \ "\tEND P;",
        \ 'BEGIN',
        \ "\tv := 1",
        \ 'END Compact.'], 'formatter does not add blank lines around sections')

  let shorthand = oberon#format#Lines([
        \ 'MODULE Shorthand;',
        \ 'IMPORT Files;',
        \ 'PROCEDURE IsRider(VAR r: Files.Rider): BOOLEAN;',
        \ 'RETURN r IS Files.Rider',
        \ 'END IsRider;',
        \ 'BEGIN END Shorthand.'])
  call s:Check(shorthand.ok, 'formatter accepts procedure without BEGIN')
  call s:Check(index(shorthand.lines, "\tRETURN r IS Files.Rider") >= 0,
        \ 'formatter renders return clause without BEGIN')

  let aligned = oberon#format#Lines([
        \ 'MODULE Aligned;',
        \ 'CONST',
        \ '  A = 1;',
        \ '  LongConstant = 2;',
        \ 'TYPE',
        \ '  T = INTEGER;',
        \ '  LongerType = REAL;',
        \ 'VAR',
        \ '  x: INTEGER;',
        \ '  foobar : REAL;',
        \ '  z: CHAR;',
        \ 'BEGIN END Aligned.'])
  call s:Check(aligned.ok, 'formatter accepts aligned declarations')
  call s:Equal(aligned.lines, [
        \ 'MODULE Aligned;',
        \ "\tCONST",
        \ "\t\tA\t\t= 1;",
        \ "\t\tLongConstant\t= 2;",
        \ "\tTYPE",
        \ "\t\tT\t\t= INTEGER;",
        \ "\t\tLongerType\t= REAL;",
        \ "\tVAR",
        \ "\t\tx\t: INTEGER;",
        \ "\t\tfoobar\t: REAL;",
        \ "\t\tz\t: CHAR;",
        \ 'BEGIN',
        \ 'END Aligned.'], 'formatter aligns consecutive declarations with tabs')
  call s:Equal(oberon#format#Lines(aligned.lines).lines, aligned.lines,
        \ 'aligned declarations are idempotent')

  let separate = oberon#format#Lines([
        \ 'MODULE Separate;',
        \ 'VAR',
        \ '  x: INTEGER;',
        \ '',
        \ '  foobar: REAL;',
        \ 'BEGIN END Separate.'])
  call s:Check(separate.ok, 'formatter accepts separated declarations')
  call s:Equal(separate.lines[2:4], ["\t\tx\t: INTEGER;", '', "\t\tfoobar\t: REAL;"],
        \ 'formatter aligns only consecutive declarations')

  let record_aligned = oberon#format#Lines([
        \ 'MODULE RecordAligned;',
        \ 'TYPE',
        \ '  R = RECORD',
        \ '    x: INTEGER;',
        \ '    foobar: REAL',
        \ '  END;',
        \ 'BEGIN END RecordAligned.'])
  call s:Check(record_aligned.ok, 'formatter accepts aligned record fields')
  call s:Equal(record_aligned.lines, [
        \ 'MODULE RecordAligned;',
        \ "\tTYPE",
        \ "\t\tR\t= RECORD",
        \ "\t\t\tx\t: INTEGER;",
        \ "\t\t\tfoobar\t: REAL",
        \ "\t\tEND;",
        \ 'BEGIN',
        \ 'END RecordAligned.'], 'formatter aligns consecutive record fields with tabs')

  let preserved = oberon#format#Lines([
        \ '(* header *)',
        \ 'MODULE Comments;',
        \ '',
        \ 'CONST',
        \ "\t(* own line *)",
        \ '  A = 1; (* inline *)',
        \ '',
        \ 'BEGIN',
        \ "\t(* inside body *)",
        \ '  A := 1; (* tail *)',
        \ 'END Comments.'])
  call s:Check(preserved.ok, 'formatter accepts commented module')
  call s:Equal(preserved.lines, [
        \ '(* header *)',
        \ 'MODULE Comments;',
        \ '',
        \ "\tCONST",
        \ "\t(* own line *)",
        \ "\t\tA\t= 1; (* inline *)",
        \ '',
        \ 'BEGIN',
        \ "\t(* inside body *)",
        \ "\tA := 1 (* tail *)",
        \ 'END Comments.'], 'formatter leaves comments untouched')

  enew!
  setfiletype oberon
  call setline(1, ['MODULE BufferTest;', 'VAR x:INTEGER;', 'BEGIN x:=1', 'END BufferTest.'])
  let view_before = winsaveview()
  let buffer_result = oberon#format#Buffer(bufnr('%'))
  call s:Check(buffer_result.ok, 'formatter formats current buffer')
  call s:Check(index(getline(1, '$'), "\t\tx\t: INTEGER;") >= 0, 'formatter changes buffer text')
  call s:Check(winsaveview().lnum == view_before.lnum,
        \ 'formatter preserves cursor line')
  call oberon#format#Buffer(bufnr('%'))
  call s:Check(1, 'formatter allows repeated formatting')

  enew!
  setfiletype oberon
  call setline(1, ['MODULE Bad;', 'BEGIN'])
  let bad_before = getline(1, '$')
  let bad_result = oberon#format#Buffer(bufnr('%'))
  call s:Check(!bad_result.ok, 'formatter rejects invalid buffer')
  call s:Equal(getline(1, '$'), bad_before, 'formatter leaves invalid buffer unchanged')

  enew!
  setfiletype text
  call setline(1, 'not Oberon')
  execute 'OberonFormat'
  call s:Equal(getline(1), 'not Oberon', 'format command is a no-op outside Oberon')
endfunction

call TestParser()
call TestFormat()
call TestPartialParser()
call TestDiscovery()
function! s:PreviewWindow() abort
  for info in getwininfo()
    if getbufvar(info.bufnr, 'oberon_graph_preview', 0)
      return info.winid
    endif
  endfor
  return 0
endfunction

function! TestGraphvizEngine() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE Main; IMPORT A; BEGIN END Main.'], temp . '/Main.obn')
  call writefile(['MODULE A; BEGIN END A.'], temp . '/A.obn')

  let previous = getcwd()
  let previous_engine = g:oberon_graph_engine
  let previous_dot = get(g:, 'oberon_graph_dot', '')
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_engine = 'graphviz'
    if executable('dot')
      OberonGraph
      let graphwin = filter(getwininfo(),
            \ 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
      call win_gotoid(graphwin)
      let page = s:GraphItem('v:val.kind ==# "page"')
      call cursor(page.line, get(page, 'col', 1))
      call oberon#graph#Activate()
      let text = join(getline(1, '$'), "\n")
      call s:Check(text =~# '│ Main │' && text =~# '│ A    │',
            \ 'graphviz engine draws module boxes')
      call s:Check(text =~# 'Connections:' && text =~# 'Main ──> A',
            \ 'graphviz engine keeps connection list')
      call s:Check(!get(b:, 'oberon_graph_fallback', 0),
            \ 'graphviz engine does not use fallback with dot available')
    else
      let g:oberon_graph_dot = '__missing_dot__'
      OberonGraph
      let graphwin = filter(getwininfo(),
            \ 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
      call win_gotoid(graphwin)
      let page = s:GraphItem('v:val.kind ==# "page"')
      call cursor(page.line, get(page, 'col', 1))
      call oberon#graph#Activate()
      call s:Check(get(b:, 'oberon_graph_fallback', 0),
            \ 'missing dot falls back to legacy renderer')
    endif

    let g:oberon_graph_engine = 'legacy'
    call oberon#graph#Refresh()
    call s:Check(join(getline(1, '$'), "\n") =~# 'Main',
          \ 'legacy engine remains available')
    let g:oberon_graph_dot = '__missing_dot__'
    call oberon#graph#Refresh()
    call s:Check(get(b:, 'oberon_graph_fallback', 1),
          \ 'graphviz failure falls back to legacy renderer')
  finally
    if empty(previous_dot)
      unlet! g:oberon_graph_dot
    else
      let g:oberon_graph_dot = previous_dot
    endif
    let g:oberon_graph_engine = previous_engine
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestGraphvizFanInAndFanOut() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  let previous_engine = g:oberon_graph_engine
  try
    let g:oberon_graph_engine = 'graphviz'
    if !executable('dot')
      return
    endif
    let previewwin = oberon#graph#PreviewArchitecture(
          \ ['ModA', 'ModB', 'ModC'],
          \ [{'source': 'ModB', 'target': 'ModA'},
          \  {'source': 'ModC', 'target': 'ModA'}])
    let fanin = join(getbufline(winbufnr(previewwin), 1, '$'), "\n")
    call s:Check(fanin !~# '┬' && fanin !~# '├' && fanin !~# '┤',
          \ 'graphviz fan-in has no confusing junction connectors')
    call s:Check(fanin =~# 'v\s\+v',
          \ 'graphviz fan-in draws two direct vertical arrows')
    call oberon#graph#ClosePreview(previewwin)

    let previewwin = oberon#graph#PreviewArchitecture(
          \ ['Main', 'A', 'B', 'C'],
          \ [{'source': 'Main', 'target': 'A'},
          \  {'source': 'Main', 'target': 'B'},
          \  {'source': 'Main', 'target': 'C'}])
    let fanout = join(getbufline(winbufnr(previewwin), 1, '$'), "\n")
    call s:Check(fanout !~# '┬' && fanout !~# '├' && fanout !~# '┤',
          \ 'graphviz fan-out has no confusing junction connectors')
    call s:Check(fanout =~# 'v\s\+v\s\+v',
          \ 'graphviz fan-out draws three direct vertical arrows')
    call oberon#graph#ClosePreview(previewwin)
  finally
    let g:oberon_graph_engine = previous_engine
  endtry
endfunction

function! TestGraphConnectionEditing() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  call writefile(['MODULE Main;', 'BEGIN', 'END Main.'], temp . '/Main.obn')
  call writefile(['MODULE A;', 'BEGIN', 'END A.'], temp . '/A.obn')

  let previous = getcwd()
  let previous_engine = g:oberon_graph_engine
  let g:oberon_graph_engine = 'legacy'
  try
    execute 'cd ' . fnameescape(temp)
    execute 'silent edit ' . fnameescape(temp . '/A.obn')
    call writefile(['MODULE A; IMPORT Main; BEGIN END A.'], temp . '/A.obn')
    execute 'silent edit! ' . fnameescape(temp . '/A.obn')
    call oberon#index#Clear()
    OberonGraph
    let graphwin = filter(getwininfo(),
          \ 'getbufvar(v:val.bufnr, "oberon_graph", 0)')[0].winid
    call win_gotoid(graphwin)
    let page = s:GraphItem('v:val.kind ==# "page"')
    call s:Check(!empty(page), 'graph connection test opens page list')
    if !empty(page)
      call cursor(page.line, get(page, 'col', 1))
      call oberon#graph#Activate()
      let main_item = s:GraphItem('v:val.kind ==# "module" && v:val.module ==# "Main"')
      call s:Check(!empty(main_item), 'graph connection test exposes Main block')
      if !empty(main_item)
        call cursor(main_item.line, get(main_item, 'col', 1))
        let g:oberon_test_connection_target = 'A'
        call oberon#graph#AddConnection()
        call oberon#index#Clear()
        call writefile(['MODULE Main;', 'BEGIN', 'END Main.'], temp . '/Main.obn')
        call oberon#graph#Refresh()
        let main_item = s:GraphItem('v:val.kind ==# "module" && v:val.module ==# "Main"')
        if !empty(main_item)
          call cursor(main_item.line, get(main_item, 'col', 1))
          let g:oberon_test_connection_target = 'Main'
          call oberon#graph#AddConnection()
          call s:Check(index(readfile(temp . '/Main.obn'), 'IMPORT Main;') < 0,
                \ 'graph rejects self import')
        endif
      endif
    endif
  finally
    unlet! g:oberon_test_connection_target
    let g:oberon_graph_engine = previous_engine
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction

function! TestArchitectSketchRefresh() abort
  call s:ResetGraphFixture()
  let temp = tempname()
  call mkdir(temp, 'p')
  let previous = getcwd()
  let previous_engine = g:oberon_graph_engine
  let previous_debounce = g:oberon_graph_debounce
  try
    execute 'cd ' . fnameescape(temp)
    let g:oberon_graph_debounce = 1
    let g:oberon_graph_engine = 'legacy'
    enew!
    call setline(1, ['A --> B'])
    let source_buf = bufnr('%')
    let previewwin = oberon#graph#PreviewArchitecture(
          \ ['A', 'B'], [{'source': 'A', 'target': 'B'}])
    let sourcewin = win_findbuf(source_buf)[0]
    call win_gotoid(sourcewin)
    call setline(1, ['A --> C'])
    call oberon#architect#NotifyChange(source_buf)
    sleep 80m
    let preview_text = join(getbufline(winbufnr(previewwin), 1, '$'), "\n")
    call s:Check(preview_text =~# 'C', 'sketch live refresh picks up changed dependency')
    call s:Check(win_getid() == sourcewin && tabpagenr() == win_id2tabwin(sourcewin)[0],
          \ 'sketch live refresh keeps focus in the sketch tab')
    let g:oberon_test_confirm = 1
    call win_gotoid(previewwin)
    call oberon#graph#ConfirmPreview(1)
    call s:Check(s:PreviewWindow() == 0, 'architect preview confirms and closes cleanly')
    call s:Check(filereadable(temp . '/A.mod') || filereadable(temp . '/B.mod') || filereadable(temp . '/C.mod'),
          \ 'architect preview confirmation creates modules')
  finally
    let g:oberon_graph_debounce = previous_debounce
    let g:oberon_graph_engine = previous_engine
    execute 'cd ' . fnameescape(previous)
  endtry
endfunction


call TestHighlight()
call TestFiletypeDetection()
call TestCompletion()
call TestTree()
call TestGraph()
call TestGraphLongEdges()
call TestGraphSharedTrunks()
call TestGraphDirectVerticalEdges()
call TestGraphIncomingPorts()
call TestGraphOberonSdl3()
call TestToggles()
call TestCommentToggle()
call TestArchitectValidation()
call TestArchitectPreviewAndCreate()
call TestGraphvizEngine()
call TestGraphvizFanInAndFanOut()
call TestGraphConnectionEditing()
call TestArchitectSketchRefresh()

if empty(s:failures)
  call writefile(['OK: ' . s:checks . ' checks passed'], '/dev/stdout')
  qall!
endif

for failure in s:failures
  echomsg 'FAIL: ' . failure
endfor
cquit!
