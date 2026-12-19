" Minimal Oberon-07 syntax: bold keywords, opaque comments and strings.

if exists('b:current_syntax')
  finish
endif

let b:current_syntax = 'oberon'

syntax case match
syntax iskeyword @,48-57,_,192-255

syntax region oberonComment start='(\*' end='\*)' contains=oberonComment
syntax region oberonString start='"' end='"' contains=oberonString

if get(g:, 'oberon_highlight_keywords', 1)
  syntax keyword oberonKeyword
        \ ARRAY BEGIN BY CASE CONST DIV DO ELSE ELSIF END FALSE FOR IF IMPORT
        \ IN IS MOD MODULE NIL OF OR POINTER PROCEDURE RECORD REPEAT RETURN
        \ THEN TO TRUE TYPE UNTIL VAR WHILE

  highlight default oberonKeyword cterm=bold gui=bold
endif
