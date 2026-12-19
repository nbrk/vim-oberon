" Minimal Oberon syntax: bold keywords, opaque comments and strings.

if exists('b:current_syntax')
  finish
endif

let b:current_syntax = 'oberon'

syntax case match
syntax iskeyword @,48-57,_,192-255

syntax region oberonComment start='(\*' end='\*)' contains=oberonComment
syntax region oberonString start='"' end='"'

if get(g:, 'oberon_highlight_keywords', 1)
  " Reserved words and predefined identifiers from common Oberon dialects.
  syntax keyword oberonKeyword
        \ ABSTRACT ABS ARRAY ASH ASR ASSERT BEGIN BOOLEAN BY BYTE CAP CASE CHAR
        \ CHR CONST COPY DEC DIV DO ELSE ELSIF END ENTIER EXCL EXTENSIBLE EXIT
        \ FALSE FLOOR FLT FOR HALT IF IMPORT IN INC INCL INTEGER IS LEN LIMITED
        \ LONG LONGINT LONGREAL LOOP LSL MAX MIN MOD MODULE NEW NIL ODD OF OR
        \ ORD PACK POINTER PROCEDURE REAL RECORD REPEAT RETURN ROR SET SHORT
        \ SHORTCHAR SHORTINT SHORTREAL SIZE THEN TO TRUE TYPE UNPK UNTIL VAL VAR
        \ WHILE WITH

  highlight default oberonKeyword cterm=bold gui=bold
endif
