# KDE macOS Theme — dotfiles

Configuração pessoal do KDE Plasma com visual macOS (base **WhiteSur-dark** + ajustes **MacOS-OLED**, **Kvantum**, **panel-colorizer** e **GTK OLED**).

## O que está versionado

`manifest.core` (padrão, ~1 MB):

| Arquivo | Função |
| --- | --- |
| `.config/kdeglobals` | Look & Feel `com.github.vinceliuice.WhiteSur-dark`, fontes Inter / JetBrains Mono, cursor `WhiteSur-cursors`, esquema de cores |
| `.config/kwinrc` | Decoração Aurorae `WhiteSur-dark`, blur, cantos arredondados, Kubik, botões estilo macOS |
| `.config/plasmashellrc`, `.config/plasmarc`, `.config/ksplashrc`, `.config/kdedefaults` | Painel flutuante, opacidade e tema do Plasma |
| `.config/Kvantum/...` | Tema Kvantum e os ajustes OLED feitos à mão (`WhiteSurDark.kvconfig`) |
| `.config/gtk-3.0/*`, `.config/gtk-4.0/*`, `.gtkrc-2.0`, `.config/xsettingsd/*` | Tema GTK `WhiteSur-Dark` + overrides pretos OLED (`gtk.css`, `colors.css`) |
| `.local/share/color-schemes/*` | `MacOS-OLED.colors`, `MacOS-OLED-Glass.colors` e variantes WhiteSur |
| `.config/panel-colorizer/presets/*` | Presets `MacOS-OLED-Glass-Dock` e `MacOS-OLED-Glass-Top` |
| `.local/share/wallpapers/*` | Papel de parede OLED-Black e WhiteSur |
| `.config/plasma-org.kde.plasma.desktop-appletsrc` | Layout do dock/painel e widgets |

`manifest.assets` (opcional, `--assets`, ~340 MB): `.themes`, `.icons`, `.local/share/aurorae`, `.local/share/icons`, `.local/share/fonts`, SVG do Kvantum. **Não é recomendado versionar** — use `./theme.sh deps` para reinstalar os temas upstream.

Os caminhos absolutos do seu `$HOME` são convertidos para `@HOME@` no repositório e restaurados no `apply`, para funcionar em qualquer usuário/máquina.

## Como usar este tema (qualquer pessoa)

O repositório é público: https://github.com/zephas/kde-macos-theme

```bash
git clone https://github.com/zephas/kde-macos-theme.git
cd kde-macos-theme
./theme.sh deps        # instala WhiteSur (KDE, GTK, ícones, cursores)
./theme.sh apply --dry-run
./theme.sh apply       # salva backup dos arquivos atuais antes de substituir
```

Depois saia e entre na sessão do KDE (ou reinicie o `plasmashell`) para aplicar tudo.

## Como publicar/modificar a sua própria versão

Faça um **fork** deste repositório (ou clone com o remote apontando para a sua conta) e então:

```bash
cd kde-macos-theme

# 1. Exportar a configuração atual do KDE para dotfiles/
./theme.sh export

# 2. Conferir o que mudou
./theme.sh status

# 3. Commit + push para o remote 'origin' (o seu fork)
./theme.sh publish
```

Se ainda não tem repositório na sua conta, o `--create` cria um repo **público** automaticamente no login autenticado, usando `gh` ou `GITHUB_TOKEN` (Personal Access Token com permissão `repo`), sem salvar o token no `.git/config`:

```bash
GITHUB_TOKEN="..." ./theme.sh publish --create kde-macos-theme --public
# ou, com o GitHub CLI instalado:
./theme.sh publish --create kde-macos-theme --public
```

Para apontar para um repositório já existente na sua conta: `./theme.sh publish --repo zephas/kde-macos-theme` (troque `zephas` pelo seu login). Sem `--repo`/`--create`, o script faz o commit e mostra o comando `git remote add` + `git push`. Também aceita `GITHUB_REPO=owner/nome`.

## Dependências externas

Instaladas por `./theme.sh deps` a partir dos repositórios oficiais:

- [vinceliuice/WhiteSur-kde](https://github.com/vinceliuice/WhiteSur-kde) — Aurorae, Kvantum, esquemas de cor, Look & Feel, wallpapers
- [vinceliuice/WhiteSur-gtk-theme](https://github.com/vinceliuice/WhiteSur-gtk-theme) — GTK3/GTK4/libadwaita
- [vinceliuice/WhiteSur-icon-theme](https://github.com/vinceliuice/WhiteSur-icon-theme)
- [vinceliuice/WhiteSur-cursors](https://github.com/vinceliuice/WhiteSur-cursors)
- Kvantum Engine, Painel Colorizer (`panel-colorizer`) e Kubik (plugins do Plasma)
- Fontes **Inter** e **JetBrains Mono**

## Atenção antes de publicar

- O `plasma-org.kde.plasma.desktop-appletsrc` guarda a lista de apps fixados e configurações de widgets. O `publish` procura padrões óbvios de segredos (`token`, `password`, `api_key`...), mas **revise o diff** com `git diff` antes de deixar o repositório público.
- Comece com repositório **privado** (`--create` sem `--public`) se tiver dúvida.
