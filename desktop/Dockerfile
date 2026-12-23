FROM lscr.io/linuxserver/webtop:debian-xfce

LABEL org.opencontainers.image.title="CCJ AI Workspace" \
      org.opencontainers.image.description="A local Linux workspace for AI development tools"

COPY install-claude.sh /usr/local/bin/ccj-install-claude
COPY launch-claude.sh /usr/local/bin/ccj-launch-claude
COPY ccj-claude.desktop /usr/share/applications/ccj-claude.desktop

RUN chmod 0755 /usr/local/bin/ccj-install-claude /usr/local/bin/ccj-launch-claude
