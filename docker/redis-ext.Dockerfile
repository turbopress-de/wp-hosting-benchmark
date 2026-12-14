# Fuegt den offiziellen WordPress-Images die PHP-Redis-Erweiterung hinzu.
#
# Ohne sie kann die Fixture den Objektcache nicht betreiben: LiteSpeed Cache
# prueft class_exists('Redis'), findet nichts und faellt still auf "kein
# Objektcache" zurueck. Genau dieser stille Fallback ist das Risiko, das
# apply_host_defaults.sh abfangen soll — pruefen laesst sich das nur, wenn die
# Fixture den bestandenen Zustand auch erreichen kann.
#
# Das Basis-Image bleibt gepinnt und wird per Build-Argument gesetzt, damit
# hier keine zweite Versionsangabe gepflegt werden muss.
ARG BASE
FROM ${BASE}

# Das cli-Image laeuft standardmaessig als www-data; Paketinstallation braucht
# root. Der urspruengliche User wird danach wiederhergestellt, damit sich das
# gebaute Image genauso verhaelt wie das Basis-Image.
USER root

RUN set -eux; \
    if command -v apt-get >/dev/null 2>&1; then \
      savedAptMark="$(apt-mark showmanual)"; \
      apt-get update; \
      apt-get install -y --no-install-recommends $PHPIZE_DEPS; \
      pecl install redis; \
      docker-php-ext-enable redis; \
      apt-mark auto '.*' > /dev/null; \
      apt-mark manual $savedAptMark > /dev/null; \
      apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false; \
      rm -rf /var/lib/apt/lists/*; \
    else \
      apk add --no-cache --virtual .wpb-build $PHPIZE_DEPS; \
      pecl install redis; \
      docker-php-ext-enable redis; \
      apk del .wpb-build; \
    fi; \
    php -r 'exit(class_exists("Redis") ? 0 : 1);'

# Zurueck auf den User des Basis-Images. `wordpress:cli-*` laeuft als www-data,
# die Apache-Variante als root — deshalb wird der Wert nicht geraten, sondern
# aus dem Image uebernommen.
ARG BASE_USER=root
USER ${BASE_USER}
