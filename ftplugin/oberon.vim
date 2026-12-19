" Filetype settings for Oberon-07.

if exists('b:did_ftplugin')
  finish
endif
let b:did_ftplugin = 1

setlocal comments=sr:(*,mb:*,ex:*),:=
setlocal commentstring=(*\ %s\ *)
setlocal formatoptions-=t
setlocal formatoptions+=croql
setlocal omnifunc=oberon#completion#Complete

let b:undo_ftplugin = 'setlocal comments< commentstring< formatoptions< omnifunc<'
