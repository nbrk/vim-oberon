augroup oberon_filetype
  autocmd!
  autocmd BufRead,BufNewFile *.obn,*.ob2 call oberon#setup#DetectFileType(0)
  autocmd BufRead,BufNewFile *.mod,*.Mod,*.MOD call oberon#setup#DetectFileType(1)
augroup END
