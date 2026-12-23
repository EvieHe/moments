# Isolated Mi deployment bridge

This branch is only a deployment bridge; source of truth remains EvieHe/mi at the pinned commit in the workflow. It must never be merged into Moments. Only the existing repository SSH configuration is referenced, never copied or exported. Remote changes are limited to the dedicated mi-material-studio service, directory and volume. No existing application, domains, router or databases are changed.
