" xeyes for Vim: two eyes in a popup image that follow the cursor.
"
" The eyes track the editor cursor using screenrow()/screencol(), so they
" keep following correctly even when the user moves between split windows.
"
" Same-size image swaps hit the fast UPD_VALID redraw path in popupwin.c,
" so only the popup's image overlay is refreshed each tick.

let s:popup_id = 0
" One-shot debounce timer that coalesces back-to-back autocmd triggers.
let s:pending_timer = 0
let s:last_key = [-1, -1, -1, -1]
" Last seen cursor screen position; updates bail out early when unchanged.
let s:last_cursor = [-1, -1]
" Cached base image: both eyes' black border + white interior, no pupils.
" Built once and copied every frame so we only have to stamp the pupils.
let s:base_blob = 0z

" Image canvas: two eyes side by side.
let s:W = 96
let s:H = 64

let s:EYE1_CX = 24
let s:EYE2_CX = 72
let s:EYE_CY  = 32
let s:EYE_R     = 22
let s:EYE_BORDER = 2
let s:WHITE_R   = s:EYE_R - s:EYE_BORDER
let s:PUPIL_R   = 6
let s:MAX_OFFSET = s:WHITE_R - s:PUPIL_R - 1

" Approximate terminal cell aspect (1:2).  Only the ratio matters for the
" gaze direction; absolute pixel size cancels out when we clamp to the
" eye's interior radius.
let s:CELL_W = 8
let s:CELL_H = 16

function! s:put_pixel(blob, x, y, r, g, b, a) abort
  if a:x < 0 || a:x >= s:W || a:y < 0 || a:y >= s:H
    return
  endif
  let l:off = (a:y * s:W + a:x) * 4
  let a:blob[l:off]     = a:r
  let a:blob[l:off + 1] = a:g
  let a:blob[l:off + 2] = a:b
  let a:blob[l:off + 3] = a:a
endfunction

" Compute pupil centre for an eye at (eye_cx, EYE_CY) staring at (tx, ty).
function! s:pupil_pos(eye_cx, tx, ty) abort
  let l:dx = a:tx - a:eye_cx
  let l:dy = a:ty - s:EYE_CY
  let l:d2 = l:dx * l:dx + l:dy * l:dy
  let l:max2 = s:MAX_OFFSET * s:MAX_OFFSET
  if l:d2 > l:max2 && l:d2 > 0
    let l:d = sqrt(1.0 * l:d2)
    let l:dx = float2nr(1.0 * l:dx * s:MAX_OFFSET / l:d)
    let l:dy = float2nr(1.0 * l:dy * s:MAX_OFFSET / l:d)
  endif
  return [a:eye_cx + l:dx, s:EYE_CY + l:dy]
endfunction

" Draw the static parts (black outer ring + white interior) of one eye.
function! s:render_eye_static(blob, cx) abort
  let l:eye_r2   = s:EYE_R * s:EYE_R
  let l:white_r2 = s:WHITE_R * s:WHITE_R

  for l:y in range(s:EYE_CY - s:EYE_R, s:EYE_CY + s:EYE_R)
    if l:y < 0 || l:y >= s:H
      continue
    endif
    for l:x in range(a:cx - s:EYE_R, a:cx + s:EYE_R)
      if l:x < 0 || l:x >= s:W
        continue
      endif
      let l:dxe = l:x - a:cx
      let l:dye = l:y - s:EYE_CY
      let l:de2 = l:dxe * l:dxe + l:dye * l:dye

      if l:de2 <= l:white_r2
        call s:put_pixel(a:blob, l:x, l:y, 240, 240, 240, 255)
      elseif l:de2 <= l:eye_r2
        call s:put_pixel(a:blob, l:x, l:y, 0, 0, 0, 255)
      endif
    endfor
  endfor
endfunction

" Stamp a black pupil disc onto an already-prepared blob.  Inlined pixel
" writes to skip the put_pixel function-call overhead per pixel.
function! s:stamp_pupil(blob, cx, cy) abort
  let l:pupil_r2 = s:PUPIL_R * s:PUPIL_R
  let l:y0 = a:cy - s:PUPIL_R < 0 ? 0 : a:cy - s:PUPIL_R
  let l:y1 = a:cy + s:PUPIL_R >= s:H ? s:H - 1 : a:cy + s:PUPIL_R
  let l:x0 = a:cx - s:PUPIL_R < 0 ? 0 : a:cx - s:PUPIL_R
  let l:x1 = a:cx + s:PUPIL_R >= s:W ? s:W - 1 : a:cx + s:PUPIL_R
  for l:y in range(l:y0, l:y1)
    let l:dy = l:y - a:cy
    let l:dy2 = l:dy * l:dy
    let l:row = l:y * s:W
    for l:x in range(l:x0, l:x1)
      let l:dx = l:x - a:cx
      if l:dx * l:dx + l:dy2 > l:pupil_r2
        continue
      endif
      let l:off = (l:row + l:x) * 4
      let a:blob[l:off]     = 0
      let a:blob[l:off + 1] = 0
      let a:blob[l:off + 2] = 0
      let a:blob[l:off + 3] = 255
    endfor
  endfor
endfunction

function! s:build_base() abort
  let s:base_blob = repeat(0z00, s:W * s:H * 4)
  call s:render_eye_static(s:base_blob, s:EYE1_CX)
  call s:render_eye_static(s:base_blob, s:EYE2_CX)
endfunction

function! s:render_frame(tx, ty) abort
  let l:blob = copy(s:base_blob)
  let l:p1 = s:pupil_pos(s:EYE1_CX, a:tx, a:ty)
  let l:p2 = s:pupil_pos(s:EYE2_CX, a:tx, a:ty)
  call s:stamp_pupil(l:blob, l:p1[0], l:p1[1])
  call s:stamp_pupil(l:blob, l:p2[0], l:p2[1])
  return l:blob
endfunction

" Cursor position relative to the popup top-left, converted to image
" pixels.  Works across window splits because screenrow/screencol are
" absolute screen coordinates.
function! s:cursor_pixel() abort
  let l:pos = popup_getpos(s:popup_id)
  if empty(l:pos)
    return [s:W / 2, s:H / 2]
  endif
  let l:dr = screenrow() - l:pos.line
  let l:dc = screencol() - l:pos.col
  let l:tx = l:dc * s:CELL_W + s:CELL_W / 2
  let l:ty = l:dr * s:CELL_H + s:CELL_H / 2
  return [l:tx, l:ty]
endfunction

function! s:do_update(timer) abort
  let s:pending_timer = 0
  if s:popup_id == 0
    return
  endif
  let l:cursor = [screenrow(), screencol()]
  if l:cursor == s:last_cursor
    return
  endif
  let s:last_cursor = l:cursor
  let [l:tx, l:ty] = s:cursor_pixel()
  let l:p1 = s:pupil_pos(s:EYE1_CX, l:tx, l:ty)
  let l:p2 = s:pupil_pos(s:EYE2_CX, l:tx, l:ty)
  let l:key = [l:p1[0], l:p1[1], l:p2[0], l:p2[1]]
  if l:key == s:last_key
    return
  endif
  let s:last_key = l:key
  let l:blob = s:render_frame(l:tx, l:ty)
  call popup_setoptions(s:popup_id, #{ image: #{ data: l:blob, width: s:W, height: s:H } })
endfunction

" Coalesce burst events: rather than redrawing inside the autocmd itself
" (which on Windows console can fight with the editor's own redraw and
" cause cursor flicker), schedule a single deferred update.
function! s:request_update() abort
  if s:popup_id == 0 || s:pending_timer != 0
    return
  endif
  let s:pending_timer = timer_start(30, function('s:do_update'))
endfunction

function! xeyes#start() abort
  if s:popup_id != 0
    call popup_close(s:popup_id)
  endif
  if s:pending_timer != 0
    call timer_stop(s:pending_timer)
    let s:pending_timer = 0
  endif
  let s:last_key = [-1, -1, -1, -1]
  let s:last_cursor = [-1, -1]
  if empty(s:base_blob)
    call s:build_base()
  endif
  let l:blob = s:render_frame(s:W / 2, s:H / 2)
  let s:popup_id = popup_create('', #{
        \ line: 2,
        \ col: &columns - 14,
        \ minwidth: 12,
        \ minheight: 4,
        \ highlight: 'Normal',
        \ zindex: 200,
        \ image: #{ data: l:blob, width: s:W, height: s:H },
        \ })

  augroup Xeyes
    autocmd!
    autocmd CursorMoved,CursorMovedI * call s:request_update()
    autocmd WinScrolled,WinEnter,VimResized * call s:request_update()
  augroup END
endfunction

function! xeyes#stop() abort
  if s:pending_timer != 0
    call timer_stop(s:pending_timer)
    let s:pending_timer = 0
  endif
  if s:popup_id != 0
    call popup_close(s:popup_id)
    let s:popup_id = 0
  endif
  augroup Xeyes
    autocmd!
  augroup END
endfunction

function! xeyes#toggle() abort
  if s:popup_id != 0
    call xeyes#stop()
  else
    call xeyes#start()
  endif
endfunction
