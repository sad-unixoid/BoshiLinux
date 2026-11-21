" highlight current line
au WinLeave * set nocursorline 
au WinEnter * set cursorline 
set cursorline 
set number
set tabstop=4
set softtabstop=4
set shiftwidth=4
set expandtab
set autoindent
set noswapfile
set smartindent
set cindent
set showcmd
set showmatch
set foldmethod=syntax
set foldlevelstart=99
set ignorecase
set hlsearch
set incsearch
set scrolloff=4
set clipboard=unnamedplus
set mouse=a
set expandtab
set laststatus=2
set statusline+=%F
" set list
" set listchars=tab:..

"inoremap (INPUT MODE)"
inoremap ({ ()<Space>{}<Left><Enter><Esc>O
inoremap #I #include<Space><><Left>
inoremap {{ {}<left><Enter><Esc>O
inoremap [[ []<Left>
xnoremap p "_dP 

"nnoremap (NORMAL MODE)"
nnoremap <F9> :w<CR>:make<CR>
nnoremap <F10> :!./%<<CR>
nnoremap <F11> :copen<CR>
nnoremap <F12> :cclose<CR>
nnoremap cd diwi
nnoremap ca vbdi
nnoremap <Space><Space> :noh<CR>diwi
nnoremap <Space><Esc> :noh<CR>
nnoremap <c-f> :ClangFormat<CR>
nnoremap <Space>n :tabnew<CR>
nnoremap <Space>w :tabclose<CR>
nnoremap <Space>o :tabnext<CR>
nnoremap <Space>i :tabprevious<CR>
nnoremap <Space>t :bel terminal<CR><C-w>18-
