" vim-xeyes: xeyes-style eyes in a popup image that follow the cursor.
" Requires Vim with the popup "image" attribute (patch 9.2.0612 or later).

if exists('g:loaded_xeyes')
  finish
endif
let g:loaded_xeyes = 1

command! XeyesStart  call xeyes#start()
command! XeyesStop   call xeyes#stop()
command! XeyesToggle call xeyes#toggle()

" Set g:xeyes_autostart = 1 to show the eyes automatically on startup.
if get(g:, 'xeyes_autostart', 0)
  augroup XeyesAutostart
    autocmd!
    autocmd VimEnter * call xeyes#start()
  augroup END
endif
