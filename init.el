;;; ~/.emacs-org/init.el -*- lexical-binding: t; -*-

;; ==========================================
;; 1. SILENCE NATIVE-COMP POPUPS (Emacs 31)
;; ==========================================
(setq native-comp-async-report-warnings-errors 'silent)
(with-eval-after-load 'warnings
  (add-to-list 'warning-suppress-types '(native-compiler)))

;; ==========================================
;; 2. PACKAGE MANAGER (MELPA + 404 PREVENTION)
;; ==========================================
(require 'package)
(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
(package-initialize)

;; Refresh MELPA once ONLY when installing a missing package (0ms on normal startup)
(defvar my/package-refreshed nil)
(advice-add 'package-install :before
            (lambda (&rest _)
              (unless my/package-refreshed
                (setq my/package-refreshed t)
                (package-refresh-contents))))

(require 'use-package)
(setq use-package-always-ensure t)

;; ==========================================
;; 3. IDENTITY, macOS KEYS, FONTS & UI
;; ==========================================
(setq user-full-name "John Doe"
      user-mail-address "john@doe.com")

(dolist (p '("/opt/homebrew/bin" "/usr/local/bin"))
  (when (file-directory-p p)
    (add-to-list 'exec-path p)
    (setenv "PATH" (concat p ":" (getenv "PATH")))))

(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))

(setq inhibit-startup-screen t
      ring-bell-function #'ignore
      make-backup-files nil
      confirm-kill-emacs nil
      ns-right-option-modifier 'left
      custom-file (locate-user-emacs-file "custom.el"))
(load custom-file 'noerror 'nomessage)

;; Maximize frame on startup
(add-hook 'window-setup-hook #'toggle-frame-maximized)

;; Match Doom's exact 16px Source Code Pro on BOTH default and fixed-pitch faces
(let ((mono-font (font-spec :family "Source Code Pro" :size 16 :weight 'medium)))
  (when (find-font mono-font)
    (set-face-attribute 'default nil :font mono-font)
    (set-face-attribute 'fixed-pitch nil :font mono-font)))

;; Relative line numbers (jitter-free) & 100-col fill
(setq-default display-line-numbers-type 'relative
              display-line-numbers-width-start t
              fill-column 100)
(dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook))
  (add-hook hook #'display-line-numbers-mode))

(recentf-mode 1)
(which-key-mode 1)

;; ==========================================
;; 4. THEME (DOOM SOLARIZED DARK)
;; ==========================================
(use-package doom-themes
  :config
  (load-theme 'doom-solarized-dark t)
  (doom-themes-org-config))

;; ==========================================
;; 5. VIM MODAL EDITING (EVIL + JK + SS)
;; ==========================================
(use-package evil
  :init
  (setq evil-want-C-u-scroll t
        evil-want-C-i-jump nil ; Keep TAB folding/unfolding Org headings
        evil-want-keybinding nil)
  :config
  (evil-mode 1)
  ;; B and E in normal + motion/visual states (so vE, dE, cE also work)
  (dolist (map (list evil-normal-state-map evil-motion-state-map))
    (define-key map (kbd "B") #'evil-first-non-blank)
    (define-key map (kbd "E") #'evil-last-non-blank))
  (define-key evil-normal-state-map (kbd "s") nil)
  (define-key evil-normal-state-map (kbd "s s") #'evil-write))

(use-package evil-collection
  :after evil
  :config
  (evil-collection-init))

(use-package evil-escape
  :after evil
  :custom
  (evil-escape-key-sequence "jk")
  (evil-escape-delay 0.3)
  :config
  (evil-escape-mode 1))

;; ==========================================
;; 6. COMPLETION & SEARCH (VERTICO + CONSULT)
;; ==========================================
(use-package vertico
  :init (vertico-mode 1))

(use-package marginalia
  :init (marginalia-mode 1))


(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  (completion-category-overrides '((file (styles partial-completion)))))

(use-package consult)

(defun my/search (&optional dir)
  "Live search DIR (or project) via ripgrep, falling back to grep."
  (interactive)
  (if (executable-find "rg")
      (consult-ripgrep dir)
    (consult-grep dir)))

;; ==========================================
;; 7. BUILT-IN DIRED PROJECT SIDEBAR (SPC o p)
;; ==========================================
(defvar my-sidebar-mode-map (make-sparse-keymap))

(define-minor-mode my-sidebar-mode
  "Clean built-in Dired project sidebar."
  :lighter " Sidebar"
  :keymap my-sidebar-mode-map
  (when my-sidebar-mode
    (dired-hide-details-mode 1)
    (setq-local truncate-lines t)
    (when (fboundp 'evil-normalize-keymaps)
      (evil-normalize-keymaps))))

(defun my/sidebar-open ()
  "Enter folder in sidebar, or open file in your main editing window."
  (interactive)
  (let ((f (dired-get-file-for-visit)))
    (if (file-directory-p f)
        (progn
          (find-alternate-file f)
          (my-sidebar-mode 1))
      (select-window (or (get-mru-window nil nil t)
                         (window-main-window)))
      (find-file f))))

(defun my/sidebar-up ()
  "Go up to parent directory inside the sidebar."
  (interactive)
  (let ((parent (file-name-directory (directory-file-name default-directory))))
    (when parent
      (find-alternate-file parent)
      (my-sidebar-mode 1))))

(defun my/sidebar-quit ()
  "Close sidebar window safely."
  (interactive)
  (if (window-parameter nil 'window-side)
      (delete-window)
    (quit-window)))

(with-eval-after-load 'evil
  (evil-define-key* 'normal my-sidebar-mode-map
    (kbd "RET") #'my/sidebar-open
    (kbd "-")   #'my/sidebar-up
    (kbd "q")   #'my/sidebar-quit))

(defun my/project-sidebar-toggle ()
  "Toggle built-in Dired sidebar on the left (Doom's SPC o p)."
  (interactive)
  (require 'dired)
  (require 'project)
  (let ((win (window-with-parameter 'window-side 'left)))
    (if win
        (delete-window win)
      (let* ((proj (project-current))
             (root (file-name-as-directory
                    (expand-file-name (if proj (project-root proj) default-directory))))
             (file (buffer-file-name))
             (buf  (dired-noselect root)))
        (with-current-buffer buf
          (my-sidebar-mode 1))
        (select-window
         (display-buffer-in-side-window
          buf '((side . left) (slot . 0) (window-width . 32))))
        (when (and file (equal (file-name-directory (expand-file-name file)) root))
          (dired-goto-file file))))))

;; ==========================================
;; 8. ORG-MODE CONFIG, FACES & HELPERS
;; ==========================================
;; Must be set BEFORE org loads
(setq local-org-directory
      (if (file-directory-p "/Volumes/GoogleDrive/My Drive/org")
          "/Volumes/GoogleDrive/My Drive/org"
        "~/org"))
(setq org-directory "~/org")

(defvar org-created-property-name "CREATED"
  "The name of the org mode property that stores the creation date of the entry.")

(defun org-set-created-property (&optional active name)
  "Set a property on the entry giving the creation time (default CREATED)."
  (interactive)
  (let* ((created (or name org-created-property-name))
         (fmt (if active "<%s>" "[%s]"))
         (now (format fmt (format-time-string "%Y-%m-%d %a %H:%M"))))
    (unless (org-entry-get (point) created nil)
      (org-set-property created now))))

(defun now ()
  "Insert string for the current time formatted like '14:34'."
  (interactive)
  (insert (format-time-string "%H:%M")))

(defun my/rifle-org-files ()
  "Full-text live search across `org-directory` (replaces helm-org-rifle)."
  (interactive)
  (my/search org-directory))

(defun my/set-specific-faces-org ()
  "Apply your custom Org heading, drawer, property, and variable-pitch faces."
  (set-face-attribute 'org-drawer nil :inherit '(shadow fixed-pitch) :weight 'normal :height 0.8)
  (set-face-attribute 'org-special-keyword nil :inherit '(shadow fixed-pitch) :weight 'normal :height 0.8)
  (set-face-attribute 'org-property-value nil :inherit '(shadow fixed-pitch) :weight 'normal :height 0.8)
  (set-face-attribute 'org-code nil :inherit '(shadow fixed-pitch))
  (set-face-attribute 'org-level-1 nil :height 1.2 :foreground "#BEA4DB")
  (set-face-attribute 'org-level-2 nil :height 1.1 :foreground "#A382FF" :slant 'italic)
  (set-face-attribute 'org-level-3 nil :height 1.1 :foreground "#5E65CC" :slant 'italic)
  (set-face-attribute 'org-level-4 nil :height 1.05 :foreground "#ABABFF")
  (set-face-attribute 'org-level-5 nil :foreground "#97bfc7")
  (set-face-attribute 'org-date nil :foreground "#ECBE7B" :height 1.0)
  (set-face-attribute 'org-document-title nil :foreground "DarkOrange3" :height 1.2)
  (set-face-attribute 'org-ellipsis nil :foreground "#4f747a" :underline nil)
  (if (find-font (font-spec :family "Roboto Slab"))
      (set-face-attribute 'variable-pitch nil :family "Roboto Slab" :height 1.2)
    (when (find-font (font-spec :family "Source Code Pro"))
      (set-face-attribute 'variable-pitch nil :family "Source Code Pro" :height 1.0))))

(add-hook 'org-mode-hook #'turn-on-auto-fill)
(add-hook 'org-mode-hook #'my/set-specific-faces-org)
(when (or (executable-find "aspell")
          (executable-find "hunspell")
          (executable-find "ispell"))
  (add-hook 'org-mode-hook #'turn-on-flyspell))

(with-eval-after-load 'org
  (setq org-startup-indented t
        org-return-follows-link t
        org-hide-emphasis-markers t
        org-ellipsis " ... "
        ;; Ignore dotfiles and .#lock.org symlinks while scanning subfolders
        org-agenda-files (when (file-directory-p "~/org/")
                           (directory-files-recursively "~/org/" "\\`[^.].*\\.org\\'"))
        org-todo-keywords '((sequence "TODO(t)" "INPROGRESS(w)" "|" "DONE(d)" "CANCELLED(c)"))
        org-refile-targets '((org-agenda-files :maxlevel . 3))
        org-refile-use-outline-path 'file
        org-outline-path-complete-in-steps nil
        org-refile-allow-creating-parent-nodes 'confirm
        org-archive-location "~/org/archive.org::"
        org-log-done t
        org-table-duration-custom-format 'hh:mm)
  ;; Multiline emphasis (guarded for forward compatibility)
  (when (and (boundp 'org-emphasis-regexp-components)
             (fboundp 'org-set-emph-re))
    (setcar (nthcdr 4 org-emphasis-regexp-components) 100)
    (org-set-emph-re 'org-emphasis-regexp-components org-emphasis-regexp-components)))

;; ==========================================
;; 9. DOOM-STYLE SPC LEADER KEYMAP
;; ==========================================
(defvar my-leader-map (make-sparse-keymap))
(defvar my-intercept-mode-map (make-sparse-keymap))

(define-minor-mode my-intercept-mode
  "Global SPC leader mode."
  :global t
  :keymap my-intercept-mode-map)

;; Files, Buffers, & Search
(keymap-set my-leader-map "SPC" #'project-find-file)
(keymap-set my-leader-map "/"   #'my/search)
(keymap-set my-leader-map ":"   #'execute-extended-command)
(keymap-set my-leader-map "f f" #'find-file)
(keymap-set my-leader-map "f r" #'consult-recent-file)
(keymap-set my-leader-map "f s" #'save-buffer)
(keymap-set my-leader-map "b b" #'consult-buffer)
(keymap-set my-leader-map "b k" #'kill-current-buffer)
(keymap-set my-leader-map "s p" #'my/search)
(keymap-set my-leader-map "s b" #'consult-line)
(keymap-set my-leader-map "s r" #'my/rifle-org-files)
(keymap-set my-leader-map "s h" #'consult-org-agenda)

;; Custom Org Insert & Local Actions
(keymap-set my-leader-map "i p" #'org-set-created-property)
(keymap-set my-leader-map "i t" #'now)
(keymap-set my-leader-map "t i" #'now)
(keymap-set my-leader-map "m t" #'org-todo)
(keymap-set my-leader-map "m r" #'org-refile)
(keymap-set my-leader-map "m A" #'org-archive-subtree)
(keymap-set my-leader-map "m d s" #'org-schedule)
(keymap-set my-leader-map "m d d" #'org-deadline)
(keymap-set my-leader-map "m o" #'org-open-at-point)

;; Agenda, Sidebar, Capture & Quit
(keymap-set my-leader-map "o a" #'org-agenda)
(keymap-set my-leader-map "n a" #'org-agenda)
(keymap-set my-leader-map "o p" #'my/project-sidebar-toggle)
(keymap-set my-leader-map "X"   #'org-capture)
(keymap-set my-leader-map "q q" #'save-buffers-kill-terminal)

;; Register Evil intercept map FIRST, then enable mode and normalize keymaps
(with-eval-after-load 'evil
  (dolist (state '(normal visual motion))
    (evil-make-intercept-map
     (evil-get-auxiliary-keymap my-intercept-mode-map state t t) state)
    (evil-define-key* state my-intercept-mode-map (kbd "SPC") my-leader-map))
  (keymap-set my-leader-map "w" evil-window-map)
  (my-intercept-mode 1)
  (evil-normalize-keymaps))
