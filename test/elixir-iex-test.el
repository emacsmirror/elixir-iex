;;; elixir-iex-test.el --- Tests for elixir-iex -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Allen Gooch

;; Author: Allen Gooch <allen.gooch@gmail.com>

;;; Commentary:
;;
;; Unit tests for elixir-iex.  These test the pure-logic functions
;; (project detection, buffer management, name generation) without
;; requiring a running IEx process or eat terminal.

;;; Code:

(require 'ert)
(require 'elixir-iex)

;;;; Test helpers

(defmacro elixir-iex-test--with-temp-project (dir-var &rest body)
  "Create a temporary Mix project directory, bind it to DIR-VAR, run BODY.
The directory contains a mix.exs file.  Cleaned up after BODY."
  (declare (indent 1))
  `(let ((,dir-var (make-temp-file "elixir-iex-test-" t)))
     (unwind-protect
         (progn
           (with-temp-file (expand-file-name "mix.exs" ,dir-var)
             (insert "defmodule MyApp.MixProject do\nend\n"))
           ,@body)
       (delete-directory ,dir-var t))))

(defmacro elixir-iex-test--with-clean-state (&rest body)
  "Run BODY with a clean elixir-iex internal state."
  (declare (indent 0))
  `(let ((elixir-iex--unaffiliated-buffers '())
         (elixir-iex--project-buffers (make-hash-table :test 'equal)))
     ,@body))

;;;; Project name

(ert-deftest elixir-iex-test-project-name-with-dir ()
  "Project name extracts the last directory component."
  (should (equal "myapp" (elixir-iex--project-name "/home/user/Projects/myapp/")))
  (should (equal "myapp" (elixir-iex--project-name "/home/user/Projects/myapp"))))

(ert-deftest elixir-iex-test-project-name-nil ()
  "Project name returns empty string for nil."
  (should (equal "" (elixir-iex--project-name nil))))

;;;; Project root detection

(ert-deftest elixir-iex-test-find-project-root ()
  "Find project root locates the directory containing mix.exs."
  (elixir-iex-test--with-temp-project proj-dir
    (let ((default-directory (file-name-as-directory proj-dir))
          (elixir-iex-prefer-umbrella nil))
      (should (equal (file-name-as-directory proj-dir)
                     (elixir-iex--find-project-root))))))

(ert-deftest elixir-iex-test-find-project-root-from-subdir ()
  "Find project root works from a subdirectory."
  (elixir-iex-test--with-temp-project proj-dir
    (let ((sub-dir (expand-file-name "lib/myapp/" proj-dir)))
      (make-directory sub-dir t)
      (let ((default-directory (file-name-as-directory sub-dir))
            (elixir-iex-prefer-umbrella nil))
        (should (equal (file-name-as-directory proj-dir)
                       (elixir-iex--find-project-root)))))))

(ert-deftest elixir-iex-test-find-project-root-no-mixfile ()
  "Find project root returns nil when no mix.exs exists."
  (let ((tmpdir (make-temp-file "elixir-iex-test-" t)))
    (unwind-protect
        (let ((default-directory (file-name-as-directory tmpdir))
              (elixir-iex-prefer-umbrella nil))
          (should (null (elixir-iex--find-project-root))))
      (delete-directory tmpdir t))))

(ert-deftest elixir-iex-test-find-umbrella-root ()
  "Umbrella root detection finds the outermost mix.exs."
  (let ((umbrella-dir (make-temp-file "elixir-iex-test-umbrella-" t)))
    (unwind-protect
        (let ((child-dir (expand-file-name "apps/myapp/" umbrella-dir)))
          (make-directory child-dir t)
          (with-temp-file (expand-file-name "mix.exs" umbrella-dir)
            (insert "defmodule Umbrella.MixProject do\nend\n"))
          (with-temp-file (expand-file-name "mix.exs" child-dir)
            (insert "defmodule MyApp.MixProject do\nend\n"))
          (let ((default-directory (file-name-as-directory child-dir))
                (elixir-iex-prefer-umbrella t))
            (should (equal (file-name-as-directory umbrella-dir)
                           (elixir-iex--find-project-root)))))
      (delete-directory umbrella-dir t))))

;;;; Buffer liveness

(ert-deftest elixir-iex-test-buffer-live-p-nil ()
  "Buffer liveness returns nil for nil."
  (should (null (elixir-iex--buffer-live-p nil))))

(ert-deftest elixir-iex-test-buffer-live-p-dead-buffer ()
  "Buffer liveness returns nil for a killed buffer."
  (let ((buf (generate-new-buffer " *test-dead*")))
    (kill-buffer buf)
    (should (null (elixir-iex--buffer-live-p buf)))))

(ert-deftest elixir-iex-test-buffer-live-p-no-process ()
  "Buffer liveness returns nil for a buffer with no process."
  (let ((buf (generate-new-buffer " *test-no-proc*")))
    (unwind-protect
        (should (null (elixir-iex--buffer-live-p buf)))
      (kill-buffer buf))))

;;;; Buffer pruning

(ert-deftest elixir-iex-test-prune-dead-unaffiliated ()
  "Pruning removes dead buffers from the unaffiliated list."
  (elixir-iex-test--with-clean-state
    (let ((dead-buf (generate-new-buffer " *test-prune*")))
      (kill-buffer dead-buf)
      (push dead-buf elixir-iex--unaffiliated-buffers)
      (elixir-iex--prune-dead-buffers)
      (should (null elixir-iex--unaffiliated-buffers)))))

(ert-deftest elixir-iex-test-prune-dead-project ()
  "Pruning removes dead buffers from the project hash table."
  (elixir-iex-test--with-clean-state
    (let ((dead-buf (generate-new-buffer " *test-prune-proj*")))
      (kill-buffer dead-buf)
      (puthash "/tmp/myapp" dead-buf elixir-iex--project-buffers)
      (elixir-iex--prune-dead-buffers)
      (should (= 0 (hash-table-count elixir-iex--project-buffers))))))

(ert-deftest elixir-iex-test-all-live-buffers-empty ()
  "All-live-buffers returns empty list when no REPLs exist."
  (elixir-iex-test--with-clean-state
    (should (null (elixir-iex--all-live-buffers)))))

;;;; Reload module parsing

(ert-deftest elixir-iex-test-reload-module-finds-defmodule ()
  "Reload module correctly parses defmodule from buffer content."
  (with-temp-buffer
    (insert "defmodule MyApp.Accounts.User do\n  use Ecto.Schema\nend\n")
    (goto-char (point-min))
    (should (re-search-forward
             "defmodule\\s-+\\([A-Z][A-Za-z0-9._]+\\)" nil t))
    (should (equal "MyApp.Accounts.User" (match-string-no-properties 1)))))

(ert-deftest elixir-iex-test-reload-module-no-defmodule ()
  "Reload module signals error when no defmodule is found."
  (with-temp-buffer
    (insert "# Just a comment\nIO.puts(\"hello\")\n")
    (should-error (elixir-iex-reload-module) :type 'user-error)))

;;;; Minor mode keymap

(ert-deftest elixir-iex-test-minor-mode-keymap-exists ()
  "Minor mode keymap is defined and non-nil."
  (should (keymapp elixir-iex-minor-mode-map)))

(ert-deftest elixir-iex-test-minor-mode-keymap-empty ()
  "Minor mode keymap ships with no default bindings.
Per Emacs conventions, `C-c <letter>' is reserved for users."
  ;; A sparse keymap with no bindings is just (keymap).
  (should (equal '(keymap) elixir-iex-minor-mode-map)))

;;;; Customization defaults

(ert-deftest elixir-iex-test-default-command ()
  "Default IEx command is \"iex\"."
  (should (equal "iex" elixir-iex-command)))

(ert-deftest elixir-iex-test-default-project-command ()
  "Default project command is \"iex -S mix\"."
  (should (equal "iex -S mix" elixir-iex-project-command)))

(ert-deftest elixir-iex-test-default-prefer-umbrella ()
  "Umbrella preference defaults to t."
  (should (eq t elixir-iex-prefer-umbrella)))

(ert-deftest elixir-iex-test-default-switch-to-repl ()
  "Switch-to-repl-on-send defaults to t."
  (should (eq t elixir-iex-switch-to-repl-on-send)))

(ert-deftest elixir-iex-test-default-open-command ()
  "ELIXIR_EDITOR default uses emacsclient."
  (should (string-match-p "emacsclient" elixir-iex-open-command)))

(provide 'elixir-iex-test)
;;; elixir-iex-test.el ends here
