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

  let private_line = index(lines, '  Private (4)') + 1
  call s:Check(foldclosed(private_line) >= 0, 'private group starts closed')
  call cursor(private_line, 1)
  silent! normal! zo
  call s:Check(foldclosed(private_line) == -1, 'private group opens')
  call oberon#tree#Refresh()
  call s:Check(foldclosed(private_line) == -1, 'refresh preserves open private group')

  let export_line = index(lines, '  CONST ExportedConst') + 1
  call cursor(export_line, 1)
  call oberon#tree#Activate()
  call s:Equal(fnamemodify(bufname('%'), ':t'), 'FixtureMod.obn', 'tree jump opens module')
  call s:Equal(line('.'), 4, 'tree jump lands on declaration')
  call win_gotoid(treewin)
  call oberon#tree#Toggle()
  call s:Check(!oberon#tree#IsOpen(), 'tree toggle closes')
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
call TestToggles()

if empty(s:failures)
  call writefile(['OK: ' . s:checks . ' checks passed'], '/dev/stdout')
  qall!
endif

for failure in s:failures
  echomsg 'FAIL: ' . failure
endfor
cquit!
