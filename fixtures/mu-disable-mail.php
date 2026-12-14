<?php
/**
 * Plugin Name: wp-hosting-benchmark — Mailversand aus
 *
 * Wird von provision.sh nach wp-content/mu-plugins/ gelegt und laeuft damit bei
 * JEDEM Request, im Web wie in WP-CLI, ohne aktivierbar oder deaktivierbar zu
 * sein.
 *
 * Warum global und nicht nur im Seed:
 *
 * 1. Messung. WooCommerce verschickt Bestellmails synchron im Request. Loeste
 *    eine gemessene Anfrage einen Mailversand aus, stuende die SMTP-Zeit in
 *    ihrer Latenz — der Benchmark maesse dann den Mailserver mit.
 * 2. Identitaet. Fehlgeschlagene Zustellungen hinterlassen je nach Hoster
 *    unterschiedliche Spuren in Options und Logs. Auf einem Testziel lief der
 *    Mailhandler bei 200 Seed-Bestellungen sichtbar in eine Drosselung.
 * 3. Anstand. Die Seed-Bestellungen tragen eine Fantasieadresse. Vier Ziele mal
 *    200 Bestellungen waeren 800 Zustellversuche pro Durchgang, die niemand
 *    haben will — am wenigsten die Zustellreputation des Hosters.
 *
 * `pre_wp_mail` (WordPress ab 5.7) bricht den Versand ab und meldet Erfolg
 * zurueck; WooCommerce sieht also keinen Fehler und verhaelt sich normal.
 */

defined( 'ABSPATH' ) || exit;

add_filter( 'pre_wp_mail', '__return_true', PHP_INT_MAX );
