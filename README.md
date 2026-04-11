# elixir-iex

An Elixir IEx REPL integration minor mode for Emacs using the
[eat](https://codeberg.org/akib/emacs-eat) terminal emulator.

## Why?

The existing [inf-elixir](https://github.com/J3RN/inf-elixir) package runs IEx
inside a `comint-mode` buffer. While comint works well for line-oriented
processes, it is not a terminal emulator. IEx's TAB completion relies on
Erlang's `:edlin` line editor, which communicates via terminal control sequences
to a real TTY. Because comint does not emulate a terminal, TAB completion
silently fails.

`elixir-iex` solves this by running IEx in an `eat` terminal buffer.
Because eat is a real terminal emulator:

- **TAB completion works natively** -- IEx sees a real terminal.
- **ANSI syntax highlighting works natively** -- IEx color codes are rendered.
- **No custom CAPF or process-filter hacks** -- the terminal does the work.

`eat` was chosen over `vterm` because it is pure Elisp (no C compilation
required), making it trivially portable.

## Installation

### From MELPA

```elisp
(use-package elixir-iex
  :ensure t
  :after (elixir-ts-mode eat)
  :hook (elixir-ts-mode . elixir-iex-minor-mode)
  :bind (:map elixir-iex-minor-mode-map
              ("C-c i i" . elixir-iex)
              ("C-c i p" . elixir-iex-project)
              ("C-c i l" . elixir-iex-send-line)
              ("C-c i r" . elixir-iex-send-region)
              ("C-c i b" . elixir-iex-send-buffer)
              ("C-c i m" . elixir-iex-reload-module)
              ("C-c i s" . elixir-iex-set-repl)))
```

### Manual

Clone this repo and add it to your `load-path`:

```elisp
(add-to-list 'load-path "/path/to/elixir-iex")
(require 'elixir-iex)
(add-hook 'elixir-ts-mode-hook #'elixir-iex-minor-mode)
```

## Commands

The minor mode keymap ships empty per Emacs conventions (`C-c <letter>`
sequences are reserved for users). The suggested bindings use the `C-c i`
prefix for compatibility with `inf-elixir`.

| Command                    | Description                  |
|----------------------------|------------------------------|
| `elixir-iex`               | Start a bare IEx session     |
| `elixir-iex-project`       | Start IEx in project context |
| `elixir-iex-send-line`     | Send current line to REPL    |
| `elixir-iex-send-region`   | Send active region to REPL   |
| `elixir-iex-send-buffer`   | Send entire buffer to REPL   |
| `elixir-iex-reload-module` | Reload module (`r/1`)        |
| `elixir-iex-set-repl`      | Choose which REPL to send to |

All launch commands accept a prefix argument (`C-u`) to prompt for a custom
command string.

## Customization

| Variable                            | Default                                      | Description                      |
|-------------------------------------|----------------------------------------------|----------------------------------|
| `elixir-iex-command`                | `"iex"`                                      | Bare IEx command                 |
| `elixir-iex-project-command`        | `"iex -S mix"`                               | Project IEx command              |
| `elixir-iex-prefer-umbrella`        | `t`                                          | Use outermost mix.exs            |
| `elixir-iex-switch-to-repl-on-send` | `t`                                          | Switch to REPL after sending     |
| `elixir-iex-open-command`           | `"emacsclient --no-wait +__LINE__ __FILE__"` | `ELIXIR_EDITOR` for IEx `open/1` |

## Development

This project uses [Eask](https://emacs-eask.github.io/) for development:

```sh
eask install-deps    # Install dependencies
eask compile         # Byte-compile
eask lint package    # Lint package metadata
eask lint checkdoc   # Lint docstrings
eask test ert        # Run tests
```

## License

MIT. See [LICENSE](LICENSE).
