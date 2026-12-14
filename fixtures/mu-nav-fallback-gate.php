<?php
/**
 * Plugin Name: wp-hosting-benchmark — Navigations-Fallback-Gate
 *
 * Wird von provision.sh nach wp-content/mu-plugins/ gelegt und laeuft bei JEDEM
 * Request (Web wie WP-CLI).
 *
 * Zweck: den nicht-deterministischen wp_navigation-Fallback von WordPress-Core
 * kontrollieren. WP_Navigation_Fallback::get_fallback() legt bei JEDEM
 * Front-End-Render einen wp_navigation-Post an, wenn noch keiner existiert.
 * Feuert waehrend der Provisionierung ein Streu-Render VOR dem Import (bevor
 * das Classic-Menue "Social menu" existiert), entsteht ein generischer
 * page-list-Fallback ("Navigation") mit niedriger post_id — der die
 * Auto-Increment-Nummerierung aller folgenden Import-Posts verschiebt und die
 * db_sha256 nicht-deterministisch kippen laesst (belegt: derselbe Host lieferte
 * mal d3db4555, mal fc295667).
 *
 * Das Gate laesst den Fallback nur zu, wenn provision.sh den Marker
 * WP_CONTENT_DIR/.wpb-allow-nav-fallback gesetzt hat. provision oeffnet ihn
 * ausschliesslich unmittelbar um den warmup (nach dem Import) und schliesst ihn
 * danach wieder. So kann kein Render waehrend des Imports einen verfruehten
 * Fallback anlegen; der kanonische Nav entsteht deterministisch beim warmup aus
 * dem importierten Classic-Menue (post_name "social-menu"). Der Filter gilt fuer
 * BEIDE Erzeugungspfade (Classic-Menue-Konvertierung UND page-list), weshalb er
 * NICHT dauerhaft aus sein darf — sonst entstuende der kanonische Nav nie.
 *
 * Kein DB-Fussabdruck: mu-plugins stehen nicht in active_plugins, der Marker
 * ist eine Datei, kein Options-Eintrag. Die db_sha256 bleibt unveraendert.
 */

defined( 'ABSPATH' ) || exit;

add_filter(
	'wp_navigation_should_create_fallback',
	static function ( $should_create ) {
		clearstatcache( true, WP_CONTENT_DIR . '/.wpb-allow-nav-fallback' );
		return file_exists( WP_CONTENT_DIR . '/.wpb-allow-nav-fallback' ) ? $should_create : false;
	},
	10,
	1
);
