" Shared by Operator Insert and Operator Append.

" Enter Insert mode {{{
" Called from the operator function (first invocation) with the cursor placed
" where Insert mode should start: key "i" inserts before the cursor, "a" after it.
"
" Multicursor (nvim 0.13+): if the operator function started Insert mode by
" itself (:startinsert), nvim would replay it at the other cursors as a plain
" "i" at their position, ignoring the {motion}. Instead, the operator function
" only moves the cursor and Insert mode is entered afterwards with a key.
" A cursor-moving operator is only replayed at the other cursors in 'follow'
" mode, so 'follow' is enabled temporarily. It is restored during the replay,
" so later motions (e.g. in a macro) don't follow.
"
" Returns 1 if this is a replay at another multicursor: then nothing else
" (count, repeat) must be set up, the primary cursor already did that.
function! operator_insert_append#EnterInsertMode(key) abort
    if get(v:, 'cascading', 0)
        call operator_insert_append#RestoreFollow()
        return 1
    endif
    if s:MulticursorActive()
        if !exists('s:saved_follow')
            let s:saved_follow = &l:follow
        endif
        setlocal follow
        " Fallback, in case nothing is replayed.
        augroup OperatorInsertAppend_restore_follow
            autocmd!
            autocmd InsertLeave * ++once call operator_insert_append#RestoreFollow()
        augroup END
    endif
    call feedkeys(a:key, 'ni')
    return 0
endfunction

function! operator_insert_append#RestoreFollow() abort
    if exists('s:saved_follow')
        let &l:follow = s:saved_follow
        unlet s:saved_follow
    endif
endfunction

function! s:MulticursorActive() abort
    if !exists('+follow')
        return 0
    endif
    let ns = nvim_create_namespace('nvim.multicursor')
    return !empty(nvim_buf_get_extmarks(0, ns, 0, -1, {'limit': 1}))
endfunction
" }}}
