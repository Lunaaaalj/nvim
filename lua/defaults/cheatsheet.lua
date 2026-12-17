-- A static, grouped keybinding cheatsheet in a floating window.
-- Open with <leader>k; close with q or <Esc>.
-- This is curated by hand. For a searchable/live list of *all* maps use <leader>?.
local M = {}

-- { "Section", { { "keys", "description" }, ... }, chapter = "ch:label" }
-- This table is the one list of keys: the <leader>k float, the dashboard's
-- daily tip and the manual's generated keys appendix
-- (scripts/manual-gen.lua → docs/manual/generated/keys.tex) all read it.
-- `chapter` is the \label of the manual chapter that explains the section.
local sections = {
  { "General", {
    { "<leader>?", "Search all keymaps (Telescope)" },
    { "<leader>k", "This cheatsheet" },
    { "<leader>w", "Save file" },
    { "<Esc>", "Clear search highlight" },
    { "<leader>z", "Toggle Zen mode" },
    { "[<Space> / ]<Space>", "Add an empty line above / below" },
  }, chapter = "ch:overview" },
  { "Colours & UI", {
    { "<leader>cs", "Pick colorscheme (live preview, remembered per dark/light)" },
    { "<leader>ub / uB", "Toggle transparent bg / dark-light scheme" },
    { "<leader>uT", "Auto dark-light (follow macOS); uB turns it off" },
    { "<leader>uc", "Cycle cursorline style: number / underline / band" },
    { "<leader>ut", "Toggle treesitter context header" },
    { "<leader>up", "Toggle precognition motion hints" },
  }, chapter = "ch:colorschemes" },
  { "Dashboard", {
    { "<leader>ua / uA", "Background art: toggle / pick (live preview, persisted)" },
    { "f / r / g / n", "Dashboard: find file / recent / grep / new buffer" },
    { "s / c / p", "Dashboard: restore session / config files / projects" },
    { "d / R / G", "Dashboard: cd to a dir / a git repo / GitHub (:Upstream)" },
    { "l / m / q", "Dashboard: Lazy / Mason / quit" },
    { "1-4 (hud-static)", "Resume the n-th CONTINUE session" },
    { "5 / 6 / 7 / 0", "Music player / LSP menu / diagnostics / new shell" },
    { "0 / 1 (hud)", "Terminal panel = real shell / event log = Claude (C-q back, O pop out)" },
    { "2 / 3 / 4 (hud)", "Buffer map (<CR> open, d delete) / peek last file / lazygit" },
  }, chapter = "ch:dashboard" },
  { "Windows, buffers & sessions", {
    { "<C-h/j/k/l>", "Move between windows (also from terminal mode)" },
    { "<leader>| / <leader>-", "Split vertically / horizontally" },
    { "<leader>\\", "Split along the longer side (repeat to tile)" },
    { "<C-w>v / <C-w>s", "Built-in vertical / horizontal split" },
    { "<C-w>o / <C-w>c / <C-w>=", "Only this / close / even out windows" },
    { "<C-w>H/J/K/L", "Move window to far left / bottom / top / right" },
    { "<C-w>< > + -", "Narrower / wider / taller / shorter" },
    { "<leader>fb", "Buffers (<C-v>/<C-x> open in a split)" },
    { "<leader>uw", "Toggle auto panel layout (stack panels on the right)" },
    { "<leader>u=", "Rebalance windows (sidebar/panels keep width)" },
    { "<Tab> / <S-Tab>", "Next / previous buffer" },
    { "<leader>x", "Close buffer (keep layout)" },
    { ":q / :q! / :wq", "Close buffer (dashboard if last); :quit = real quit" },
    { "<leader>qq", "Quit Neovim" },
    { "<leader>qs / ql", "Session: restore for cwd / restore last" },
    { "<leader>qS / qd", "Session: select / don't save on exit" },
  }, chapter = "ch:windows" },
  { "Files & navigation", {
    { "<leader>ff / ft", "Find files / TODOs (Telescope)" },
    { "<leader>sr / sR", "Search & replace / replace selection (grug-far)" },
    { "<leader>n", "Toggle Neo-tree" },
    { "w (neo-tree)", "Open file in a picked window (letter hints)" },
    { "s / S / t (neo-tree)", "Open in vsplit / split / new tab" },
    { "Y / gO (neo-tree)", "Copy path (pick form) / reveal in Finder" },
    { "F / g/ (neo-tree)", "Find files / live grep inside the node's directory" },
    { "<leader>e / E", "Columns explorer at file / cwd (mini.files; = applies edits)" },
    { "-", "Oil: open parent dir (edit filesystem)" },
    { "<leader>;", "Breadcrumbs: pick a winbar segment (dropbar)" },
    { "[; / ];", "Breadcrumbs: context start / next context" },
    { "s / S", "Flash jump (2-char) / treesitter select" },
    { "r / <C-s>", "Flash remote (operator) / toggle Flash in search" },
    { "zR / zM / zr", "Open all / close all / open non-excluded folds" },
    { "]t / [t", "Next / prev TODO" },
    { "<leader>Ha / Hh", "Harpoon: add file / menu" },
    { "<leader>1-4", "Jump to harpoon file 1-4" },
  }, chapter = "ch:navigation" },
  { "LSP, diagnostics & format", {
    { "gd / gD", "Go to definition / declaration" },
    { "gr / gi / gy", "References / implementation / type definition" },
    { "K", "Peek fold / hover docs (cycle providers with <C-n>/<C-p>)" },
    { "gK", "Hover: select provider" },
    { "<leader>rn / ca", "Rename symbol / code action" },
    { "<leader>D", "Diagnostic float" },
    { "[d / ]d", "Prev / next diagnostic" },
    { "<leader>cf", "Format buffer (conform)" },
    { "<leader>uf / uh", "Toggle format on save / inlay hints" },
    { "<leader>xx / xb", "Trouble: workspace / buffer diagnostics" },
    { "<leader>xs / xl", "Trouble: document symbols / LSP refs & defs" },
    { "<leader>xt / xq", "Trouble: TODOs / quickfix" },
  }, chapter = "ch:lsp" },
  { "Language references", {
    { "<leader>K", "Reference page (C/C++/Python/R; K follows inside)" },
    { "<leader>fd", "Search reference topics (Telescope)" },
    { ":Ref / :RefSearch", "Open a topic / search a language's topics" },
  }, chapter = "ch:references" },
  { "Completion & snippets", {
    { "<C-Space> / <C-e>", "Trigger / abort completion" },
    { "<CR>", "Confirm the selected item" },
    { "<Tab> / <S-Tab>", "Next / prev item; expand or jump in a snippet" },
  }, chapter = "ch:completion" },
  { "Text objects & operators", {
    { "af / if", "Function outer / inner" },
    { "ac / ic", "Class outer / inner" },
    { "aa / ia", "Parameter outer / inner" },
    { "<leader>sp / sP", "Swap parameter next / prev" },
    { "]m / [m", "Next / prev function start" },
    { "ys / ds / cs", "Surround: add / delete / change (ysiw\")" },
    { "gcc / gbc / gc / gb", "Comment line / block / motion / block motion" },
    { "<leader>j", "TreeSJ: toggle split/join block" },
  }, chapter = "ch:text-objects" },
  { "Terminals", {
    { "<C-\\> / <leader>tt", "Toggle last used terminal (2<C-\\> = shell #2)" },
    { "<leader>tn / t. / tg", "New shell: cwd / file's dir / project root" },
    { "<leader>ts / te", "Terminal picker (preview) / neo-tree tab" },
    { "<leader>tf / th", "Current terminal as float / bottom panel" },
    { "<leader>tl", "Send line / selection to terminal" },
    { "<leader>tr / tq", "Re-run last command / output → quickfix" },
    { "<leader>tk / tm", "Kill / rename current terminal" },
    { "<leader>tp / tN / tR", "Python / Node / R REPL terminal" },
    { "<Esc><Esc>", "Terminal mode → normal mode" },
  }, chapter = "ch:terminals" },
  { "Claude Code", {
    { "<leader>ac / af", "Toggle / focus the Claude panel" },
    { "<leader>ar / aC", "Resume / continue session" },
    { "<leader>an / aR", "New / resume chat in a buffer" },
    { "<leader>al", "Chat list (neo-tree Claude tab)" },
    { "<leader>am", "Select model" },
    { "<leader>ab", "Add current buffer to context" },
    { "<leader>as", "Send selection (v) / add file (tree)" },
    { "<leader>aa / ad", "Accept / reject diff" },
  }, chapter = "ch:claude" },
  { "Writing & spelling", {
    { "<leader>us", "Toggle spell-check" },
    { "]s / [s / z= / zg", "Next / prev misspelling, suggest, add word" },
    { "<leader>sa", "Spell audit: fix/skip/ignore/add each issue, auto-next" },
    { "<leader>Wg / WG", "Grammar audit with Claude (+ style), walk issues" },
    { "<leader>Wp", "Grammar audit of this paragraph" },
    { "<leader>Ws", "Restyle: rewrite paragraphs to follow STYLE.md (diff walk)" },
    { "<leader>WS", "Check against STYLE.md, finding by finding (t talk, m TODO)" },
    { "<leader>Wo", "Reverse outline: summary, role, flags per paragraph" },
    { "<leader>Wa", "Rigor review: loose arguments, claims, evidence (m = TODO)" },
    { "<leader>Wr / Wq", "Rewrite / ask about paragraph or selection" },
    { "<leader>Wc", "Writing companion chat (split)" },
    { "<leader>Wl / Wn", "Issues left for later / needing your input (quickfix)" },
    { "<leader>Wm", "Pick a task's model for this session" },
    { "<leader>Wd / Wx", "Toggle / clear AI writing diagnostics" },
  }, chapter = "ch:writing" },
  { "Notebooks (buffer-local: .ipynb .qmd .Rmd, # %% scripts)", {
    { "<leader>mr", "Run cell (visual: selection)" },
    { "<leader>mn", "Run cell, go to next" },
    { "<leader>ma / mk / mj", "Run all / above / this + below" },
    { "<leader>ml / me / mR", "Run line / operator / re-run Molten's cell" },
    { "]c / [c", "Next / previous cell" },
    { "ij / aj", "Cell text object (code / with fences)" },
    { "<leader>mo / mO", "New cell below / above" },
    { "<leader>mi / mI", "Start project kernel / pick kernel" },
    { "<leader>mx / mX", "Interrupt / restart kernel" },
    { "<leader>mE", "Cells: REPL terminal / Molten" },
    { "<leader>ms / mh", "Show / hide output" },
    { "<leader>mf", "Full output in a split" },
    { "<leader>md", "Delete cell output" },
    { "<leader>mv / mg / mb", "Last plot in a split / system viewer / browser" },
    { "<leader>mp", "Plot paper: theme / white" },
  }, chapter = "ch:notebooks" },
  { "Quarto & CSV", {
    { "<leader>pv / pF / pk", "Quarto: PDF preview split / follow / close" },
    { "<leader>op / oP", "Quarto: start / stop browser preview" },
    { "<leader>uv", "CSV/TSV: toggle table view" },
  }, chapter = "ch:quarto" },
  { "LaTeX (VimTeX)", {
    { "<leader>ll / lo", "Compile continuous / once" },
    { "<leader>lv / lV", "Preview PDF in a kitty split / system viewer" },
    { "<leader>lF", "Toggle live follow (preview tracks the cursor)" },
    { "<leader>lk / lK", "Stop compile / stop all" },
    { "<leader>lc / lC", "Clean aux / aux + PDF" },
    { "<leader>le / lg", "Error list / raw compiler output" },
    { "<leader>lt", "Toggle table of contents" },
    { "<leader>ls / li", "Compiler status / project info" },
    { "<leader>lw / ld", "Word count / package docs" },
    { "<leader>lm / lx", "List insert-mode math maps / reload VimTeX" },
    { "ie / ae", "Inside / around environment" },
    { "i$ / a$", "Inside / around math zone" },
    { "id / ad", "Inside / around delimiter" },
    { "cse / dse", "Change / delete surrounding environment" },
    { "csc / dsc", "Change / delete surrounding command" },
    { "csd / dsd / tsd", "Change / delete / toggle-size surrounding delimiter" },
    { "]] / [[", "Next / prev section" },
    { "mk / dm", "Snippet: inline / display math (insert)" },
    { "@a / @W / //", "Snippet: \\alpha / \\Omega / \\frac (math zone)" },
  }, chapter = "ch:latex" },
  { "Typst", {
    { "<leader>lv / lF / lk", "Typst: live preview / follow / close" },
    { "<leader>lo / lV / le", "Typst: compile to PDF / open externally / errors" },
    { "<leader>ln", "Typst: new document from a template (:TypstNew)" },
    { "mk dm x2 @a //", "Snippets (alpha, frac(), x_2), math detected by treesitter" },
  }, chapter = "ch:typst" },
  { "Markdown preview", {
    { "<leader>pv / pF", "Markdown: preview in a split / live follow" },
    { "<leader>ps", "Markdown: preview style picker (per file / <C-d> default)" },
  }, chapter = "ch:markdown" },
  { "PDF viewer", {
    { "j k / J K", "Scroll (flows across pages) / turn page" },
    { "h l / gg G", "Pan or turn page / first, last page ({N}G)" },
    { "+ - 0 w / s", "Zoom in / out / fit page / width; s spread" },
    { "/ n N", "Search the text, next / previous match" },
    { "click, <CR>", "Follow link / jump to source; <C-o> back" },
    { "c x z f", "Colours, clear, reading float, live follow" },
    { "r q ?", "Re-render, close, list keys" },
  }, chapter = "ch:pdf-viewer" },
  { "Git", {
    { "<leader>gg", "Open LazyGit" },
    { "<leader>gd / gc", "Diffview: open / close" },
    { "<leader>gh / gH", "Diffview: file history / repo history" },
    { "<leader>gw", "Switch worktree (cd; :Worktree [name])" },
    { "]c / [c", "Next / prev hunk (gitsigns)" },
    { "<leader>hs / hr", "Stage / reset hunk (visual: lines)" },
    { "<leader>hS / hR", "Stage / reset buffer" },
    { "<leader>hp / hi", "Preview hunk float / inline" },
    { "<leader>hb / tb", "Blame line / toggle line blame" },
    { "<leader>hd / hD", "Diff against index / parent commit" },
    { "<leader>hq / hQ", "Hunk / all hunks → quickfix" },
    { "<leader>tw / ih", "Toggle word diff / hunk text object" },
    { "co / ct / cb / c0", "Conflict: ours / theirs / both / none" },
    { "]x / [x", "Next / prev git conflict" },
  }, chapter = "ch:git" },
  { "GitHub (upstream.nvim)", {
    { "<leader>Go / Gi / Gp / Gr", "Float: last tab / issues / PRs / review requests" },
    { "<leader>Gn / Gc", "New issue / create PR from branch (Claude drafts it)" },
    { "c e x", "In float: comment / edit / close-reopen" },
    { "l a M v", "In float: labels / assignees / milestone / reviewers" },
    { "m o n", "In float: merge / check out / new issue-PR" },
    { "R / A / L", "In float: review PR (run: re-run) / AI menu / run log" },
    { ":w in compose", "Submit (comment, issue, PR, review body)" },
    { "c r x ]t S A", "Review: comment / reply / resolve / next thread / submit / AI" },
  }, chapter = "ch:github" },
  { "Project settings", {
    { "<leader>,", "Settings float (.nvim/settings.json + .clang-format/.clangd)" },
    { "⏎ / x / f", "In float: edit / reset to inherited / filetype scope" },
    { "e / T / ⇥ 1-5", "In float: raw JSON / trust the file / tabs" },
    { "<leader>bb / br / bt", "Project build / run / test command in a terminal" },
  }, chapter = "ch:project-settings" },
  { "Test (Neotest)", {
    { "<leader>Tr", "Run nearest test (C/C++: builds the CMake project first)" },
    { "<leader>Tf", "Run test file" },
    { "<leader>Ts / To", "Toggle test summary / output" },
    { "<leader>Td", "Debug nearest test (DAP)" },
    { "<leader>TX", "Stop tests" },
  }, chapter = "ch:testing" },
  { "Debug (DAP)", {
    { "<leader>dc", "Continue; no session: build + debug the last target (picker first time)" },
    { "<leader>da", "Debug with arguments… (remembered per target)" },
    { "<leader>dT", "Choose what to debug (CMake target / executable / this file / module…)" },
    { "<leader>dl / dR", "Rebuild + run last / restart" },
    { "<leader>dA", "Attach (process, debugpy host:port, file in a terminal)" },
    { "<leader>dx / dp", "Terminate (no session: close UI) / pause" },
    { "<leader>dn / di / de", "Step over / into / out" },
    { "<leader>dC", "Run to cursor" },
    { "<leader>dk / dj", "Frame up (caller) / down" },
    { "<leader>db / dB / dL", "Breakpoint / conditional / log point (saved across restarts)" },
    { "<leader>dX / dE", "Clear all breakpoints / exception breakpoints" },
    { "<leader>dh / dw", "Evaluate / add watch (word or selection)" },
    { "<leader>dr / du", "REPL / toggle the debug UI" },
    { "<leader>dJ", "Python: justMyCode on/off" },
  }, chapter = "ch:debugging" },
  { "Notifications", {
    { "<leader>sn / sN / sl", "Notifications: centre (drawer) / search (inbox) / log" },
    { "<leader>sd", "Dismiss visible notifications" },
    { "<leader>uN", "Notification focus mode: only errors pop up" },
  }, chapter = "ch:notifications" },
  { "Sounds", {
    { "<leader>uS", "Toggle sound cues (off every session; :Sounds demo)" },
    { "<leader>uC / ui", "Chatter sounds, each its own switch: Claude talking + working watch / terminal (typing + output)" },
  }, chapter = "ch:sounds" },
  { "Music (Apple Music)", {
    { "<leader>Mo", "Player: library browser + now playing" },
    { "<leader>Mp", "Play / pause (launches Music if needed)" },
    { "<leader>Mn / MN", "Next / previous track" },
    { "<leader>Ms", "Search songs (player, Songs tab, filter open)" },
    { "l / h / ⏎ / a", "In player: open / back / play / add to queue" },
    { "⇥ 1-5 / o / /", "In player: tabs / reveal the playing song / filter" },
    { "hjkl / ⏎ / P / ⌫", "Cover grid: move / open / play / back" },
    { "␣ n p < > - + s r", "In player: pause, skip, seek, volume, shuffle, repeat" },
  }, chapter = "ch:music" },
  { "Zotero (ibid.nvim)", {
    { "<leader>Zc / ZC", "Cite from picker (⇥ marks several) / Zotero's picker" },
    { "<leader>Zs / ZS", "Sync the document's .bib / re-export all" },
    { "<leader>Zi / Zp / Zz / Zu", "Item card / PDF / show in Zotero / DOI" },
    { "<leader>Zb / Zr", "Yank BibTeX entry / formatted reference" },
    { "<C-y> <C-b> <C-r> <C-o>", "In picker: yank key / BibTeX / reference / PDF" },
  }, chapter = "ch:zotero" },
  { "Fun", {
    { "<leader>fml", "Make it rain (cellular automaton)" },
    { "<leader>flife", "Game of Life (cellular automaton)" },
    { "<leader>ty / tY", "Typing practice / typing stats (typr)" },
  }, chapter = "ch:fun" },
}

-- exported for the dashboard's key tip (header_art/static_mods/tip.lua)
M.sections = sections

local ns = vim.api.nvim_create_namespace("cheatsheet")

-- Build the rendered lines plus a list of highlight instructions.
local function build()
  -- widest key string, so descriptions line up in a column
  local keycol = 0
  for _, sec in ipairs(sections) do
    for _, row in ipairs(sec[2]) do
      keycol = math.max(keycol, #row[1])
    end
  end

  local lines = {}
  local hls = {} -- { line, col_start, col_end, group }
  local title = "  Keybindings   ·   q / <Esc> to close"
  table.insert(lines, title)
  table.insert(hls, { #lines - 1, 0, -1, "Title" })
  table.insert(lines, "")

  for _, sec in ipairs(sections) do
    table.insert(lines, "  " .. sec[1])
    table.insert(hls, { #lines - 1, 0, -1, "Function" })
    for _, row in ipairs(sec[2]) do
      local keys = row[1]
      local line = "    " .. keys .. string.rep(" ", keycol - #keys) .. "   " .. row[2]
      table.insert(lines, line)
      -- highlight just the key portion
      table.insert(hls, { #lines - 1, 4, 4 + #keys, "Keyword" })
    end
    table.insert(lines, "")
  end

  return lines, hls
end

function M.open()
  local lines, hls = build()

  local width = 0
  for _, l in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(l))
  end
  width = width + 2
  local height = #lines

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_add_highlight(buf, ns, h[4], h[1], h[2], h[3])
  end
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "cheatsheet"

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2 - 1),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " nvim ",
    title_pos = "center",
  })
  vim.wo[win].cursorline = false
  -- inherit transparency from the global ColorScheme autocmd
  vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder"

  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end, { buffer = buf, nowait = true, silent = true })
  end
end

return M
