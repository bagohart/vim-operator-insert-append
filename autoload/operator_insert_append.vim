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

" Dot-repeat without vim-repeat (nvim 0.13+) {{{
" After the operator, nvim records the Insert mode session that follows as the
" last change, so "." would only repeat the plain insert. When that session is
" finished (the CmdAtom event), make "g@{motion}" the last change again:
" execute it once more as a dummy run of a:repeat_opfunc, which only restores
" the state. Then "." calls a:repeat_opfunc, which inserts the same text again.
" This must be typed keys (feedkeys() with "t"): "." repeats the last change
" atom, and ":normal" is not one.
function! operator_insert_append#SetupDotRepeat(repeat_opfunc) abort
    if !exists('##CmdAtom')
        return
    endif
    let s:repeat_opfunc = a:repeat_opfunc
    augroup OperatorInsertAppend_dot_repeat
        autocmd!
        autocmd CmdAtom * ++once call s:RestoreRedo(v:event)
    augroup END
endfunction

function! s:RestoreRedo(atom) abort
    if mode() !=# 'n'
        return
    endif
    " The operator is a subatom of the mapping that invoked it.
    let operators = filter(copy(get(a:atom, 'atoms', [a:atom])), {_, a -> get(a, 'operator', '') ==# 'g@'})
    if empty(operators) || getreg('.') ==# ''
        return
    endif
    let operator = operators[-1]
    let s:repeat_text = getreg('.')
    let s:dummy_run = {
                \ 'view': winsaveview(),
                \ 'change_start': getpos("'["),
                \ 'change_end': getpos("']"),
                \ 'follow': &l:follow,
                \ }
    " The dummy run must not cascade to other multicursors.
    setlocal nofollow
    " Start where the operator started, so the {motion} works the same way.
    call cursor(operator.pos[0], operator.pos[1] + 1)
    let &operatorfunc = s:repeat_opfunc
    call feedkeys(operator.keys, 'nti')
    " Restores 'follow', and the rest in case the {motion} fails and the
    " operator function is not called.
    augroup OperatorInsertAppend_dot_repeat
        autocmd!
        autocmd SafeState * ++once call s:FinishDummyRunOnSafeState()
    augroup END
endfunction

" Called by the dummy run of the operator function, or on SafeState.
function! s:FinishDummyRun() abort
    if !exists('s:dummy_run')
        return
    endif
    call setpos("'[", s:dummy_run.change_start)
    call setpos("']", s:dummy_run.change_end)
    call winrestview(s:dummy_run.view)
    " Restore 'follow' only on SafeState: if it was on again when the
    " operator function returns, the dummy run would cascade.
    let s:restore_follow = s:dummy_run.follow
    unlet s:dummy_run
endfunction

function! s:FinishDummyRunOnSafeState() abort
    call s:FinishDummyRun()
    if exists('s:restore_follow')
        let &l:follow = s:restore_follow
        unlet s:restore_follow
    endif
endfunction

" For the repeat_opfunc: the text to insert, or '' during the dummy run.
function! operator_insert_append#RepeatText() abort
    if exists('s:dummy_run')
        call s:FinishDummyRun()
        return ''
    endif
    return get(s:, 'repeat_text', '')
endfunction
" }}}
