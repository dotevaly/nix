{ pkgs }:

let
  lib = pkgs.lib;

  sources = [
    pkgs.vscode-extensions
    pkgs.nix-vscode-extensions.vscode-marketplace
    pkgs.nix-vscode-extensions.open-vsx
  ];

  resolve =
    id:
    let
      path = lib.splitString "." id;

      matches = builtins.filter (source: lib.hasAttrByPath path source) sources;
    in
    if matches == [ ] then
      throw "VS Code extension unavailable: ${id}"
    else
      lib.getAttrFromPath path (builtins.head matches);

  extensionIds = [
    # C/C++ and embedded development
    "ms-vscode.cpptools"
    "ms-vscode.cpptools-extension-pack"
    "ms-vscode.cpptools-themes"
    "ms-vscode.cmake-tools"
    "ms-vscode.makefile-tools"
    "ms-vscode.vscode-serial-monitor"
    "platformio.platformio-ide"
    "llvm-vs-code-extensions.vscode-clangd"

    # Python
    "ms-python.python"
    "ms-python.debugpy"
    "ms-python.vscode-pylance"

    # Go and Rust
    "golang.go"
    "rust-lang.rust-analyzer"

    # Java
    "redhat.java"
    "vscjava.vscode-java-debug"
    "vscjava.vscode-java-dependency"
    "vscjava.vscode-java-pack"
    "vscjava.vscode-java-test"
    "vscjava.vscode-gradle"
    "vscjava.vscode-maven"

    # PHP
    "devsense.composer-php-vscode"
    "devsense.intelli-php-vscode"
    "devsense.phptools-vscode"
    "devsense.profiler-php-vscode"

    # Web development
    "ecmel.vscode-html-css"
    "firefox-devtools.vscode-firefox-debug"
    "ms-edgedevtools.vscode-edge-devtools"
    "ritwickdey.liveserver"

    # Databases
    "cweijan.vscode-postgresql-client2"
    "cweijan.dbclient-jdbc"

    # Git and project management
    "alefragnani.project-manager"
    "codezombiech.gitignore"
    "mhutchie.git-graph"
    "shaharkazaz.git-merger"
    "ziyasal.vscode-open-in-github"

    # Remote development
    "ms-vscode-remote.remote-ssh"
    "ms-vscode-remote.remote-ssh-edit"
    "ms-vscode.remote-explorer"

    # AI and Azure
    "ollama.ollama"
    "ms-azuretools.vscode-azure-github-copilot"
    "ms-azuretools.vscode-azure-mcp-server"
    "ms-azuretools.vscode-azureresourcegroups"

    # NixOS and development environments
    "jnoortheen.nix-ide"
    "mkhl.direnv"

    # File formats and editor utilities
    "tamasfe.even-better-toml"
    "redhat.vscode-yaml"
    "yzhang.markdown-all-in-one"
    "ms-vscode.hexeditor"
    "editorconfig.editorconfig"

    # Absolutely essential infrastructure
    "roylatgnail.gay-gay-homosexual-gay"
    "ruby0b.pride-themes"
  ];

in
builtins.map resolve extensionIds
