# Paste no Pterodactyl (EnderCraft)

Um container com a tela (`lucko/paste`), o armazenamento (`bytebin`) e o nginx.

- Egg: `container/egg-paste.json`. Imagem: `ghcr.io/endercraftbr/paste:latest`.
- Ler um log é público para quem tem o link. Enviar exige o cabeçalho `X-Paste-Key` igual a `PASTE_UPLOAD_KEY` ou, se vazia, ao conteúdo de `/home/container/.upload-key` (gerado no primeiro início).
- O botão de salvar da tela não funciona para visitantes, de propósito.
- Os logs ficam em `/home/container/content` e expiram em `PASTE_EXPIRY_DAYS` (90).
- O filtro de IPs e segredos fica no bot (`esterbot`, `LogSanitizer`), antes do envio.
