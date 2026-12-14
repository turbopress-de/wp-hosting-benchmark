<?php
/**
 * Plugin Name: wp-hosting-benchmark — oembed-Remote-Fetch aus
 *
 * Wird von provision.sh nach wp-content/mu-plugins/ gelegt und laeuft bei JEDEM
 * Request (Web wie WP-CLI).
 *
 * Zweck: nicht-deterministische oembed-Caches verhindern. Rendert ein echtes
 * Ziel MIT Outbound (bei h2 beobachtet) einen Post mit klassischem
 * Auto-Embed (rohe URL im Inhalt), holt WordPress die Einbettung remote und
 * legt sie in postmeta ab: `_oembed_<hash>` (iframe/blockquote oder
 * `{{unknown}}`) und `_oembed_time_<hash>` (Unix-Wall-Clock). Das haengt an
 * Outbound-Konnektivitaet, der Verfuegbarkeit des Providers und der Uhrzeit —
 * drei nicht-deterministische Faktoren. Die Fixture (local, kein Outbound)
 * erzeugt diese Eintraege nie; auf h2 tauchten in der woo-Phase 16 zusaetzliche
 * postmeta-Zeilen auf und kippten die db_sha256 (11ec3e4c statt 91abbe67).
 *
 * Gegenmassnahme: den Auto-Embed-Render-Filter (WP_Embed::autoembed, an
 * `the_content` & Co. mit Prioritaet 8) entfernen. Dann laeuft
 * WP_Embed::shortcode() beim Rendern nicht, es wird nichts remote geholt und
 * nichts gecacht. Der Fixture-Import ist NICHT betroffen: `wp import` schreibt
 * die (deterministischen) `_oembed`-postmeta direkt ueber add_post_meta, nicht
 * ueber autoembed. Auch der Block-Embed (`core/embed`) ist unberuehrt: dessen
 * HTML steht schon im Blockmarkup und wird beim Rendern nicht neu geholt.
 *
 * Kein DB-Fussabdruck: mu-plugins stehen nicht in active_plugins. Der Filter
 * betrifft nur das Rendern (HTML), nicht den Datenbankinhalt — ausser dass er
 * genau die nicht-deterministischen oembed-Caches verhindert.
 */

defined( 'ABSPATH' ) || exit;

add_action(
	'init',
	static function () {
		if ( ! isset( $GLOBALS['wp_embed'] ) || ! ( $GLOBALS['wp_embed'] instanceof WP_Embed ) ) {
			return;
		}
		$embed = $GLOBALS['wp_embed'];

		// Bekannt waren diese drei Auto-Embed-Pfade (feste Liste, historisch):
		//   remove_filter( 'the_content',         array( $embed, 'autoembed' ), 8 );
		//   remove_filter( 'widget_text_content', array( $embed, 'autoembed' ), 8 );
		//   remove_filter( 'the_excerpt_embed',   array( $embed, 'autoembed' ), 8 );
		// Diese Iteration ist DEFENSE-IN-DEPTH, nicht der eigentliche Schluss.
		// Belegt (Backtrace auf h2): der Leak kam NICHT ueber einen Filter,
		// sondern ueber 'render_block_core_pattern', das WP_Embed::autoembed
		// DIREKT als Methode auf den Pattern-Inhalt aufruft (do_blocks ->
		// render_block_core_pattern -> WP_Embed::autoembed -> shortcode ->
		// wp_oembed_get). Ein direkter Methodenaufruf ist von remove_filter
		// unberuehrt — deshalb schloss die feste Liste (und auch die Iteration)
		// die Klasse nicht. Der eigentliche Schluss sitzt unten an der
		// gemeinsamen Engstelle (pre_oembed_result + {{unknown}}-Block).
		//
		// Trotzdem behalten: autoembed ZIELGENAU von JEDEM Hook entfernen, an dem
		// GENAU diese $wp_embed-Instanz mit der Methode 'autoembed' haengt (fuer
		// den regulaeren the_content-/Feed-/Widget-Render). Andere Callbacks am
		// selben Hook und gleichnamige Methoden anderer Objekte bleiben
		// unberuehrt; WP_Embed::run_shortcode ([embed]-Shortcodes) ebenfalls.
		global $wp_filter;
		$targets = array();
		foreach ( $wp_filter as $hook => $obj ) {
			if ( ! ( $obj instanceof WP_Hook ) ) {
				continue;
			}
			foreach ( $obj->callbacks as $prio => $cbs ) {
				foreach ( $cbs as $cb ) {
					$f = isset( $cb['function'] ) ? $cb['function'] : null;
					if ( is_array( $f ) && count( $f ) === 2
						&& $f[0] === $embed          // exakt die globale WP_Embed-Instanz
						&& $f[1] === 'autoembed' ) {
						// (hook, prio) erst sammeln, nicht waehrend der Iteration entfernen.
						$targets[] = array( $hook, $prio );
					}
				}
			}
		}
		foreach ( $targets as $t ) {
			// Prioritaet muss stimmen — der Hook merkt sie sich beim Entfernen.
			remove_filter( $t[0], array( $embed, 'autoembed' ), $t[1] );
		}
	},
	1
);

// Der eigentliche Schluss der Klasse: zwei Hebel an der gemeinsamen Engstelle
// wp_oembed_get, unabhaengig davon, WER den oembed anstoesst (the_content-Filter,
// direkter render_block_core_pattern-Aufruf, [embed]-Shortcode).
//
// Hebel 1 — Remote-Fetch kappen. pre_oembed_result kurzschliesst
// WP_oEmbed::get_html(): ein Rueckgabewert != null verhindert jeden HTTP-Aufruf.
// '' liefert ein leeres Ergebnis. Die historischen XML-_oembed_ laufen ueber
// WP_Import::process_post_meta (add_post_meta), NICHT ueber wp_oembed_get — sie
// sind davon unberuehrt.
add_filter( 'pre_oembed_result', '__return_empty_string', 1 );

// Hebel 2 — Fehlschlag-Cache unterbinden. WP_Embed::shortcode() schreibt bei
// leerem $html `update_post_meta( $post_id, '_oembed_<hash>', '{{unknown}}' )`
// (ohne _oembed_time_). Genau diese nicht-deterministische Fehlschlag-Zeile
// wird kurzgeschlossen — und NUR sie: verankert am _oembed_-Praefix UND am Wert
// exakt '{{unknown}}'. `===` ist typsicher (ein Nicht-String-Meta-Wert ergibt
// schlicht false, kein Crash), `strpos` laeuft nur auf dem als String
// geprueften Key. Historische _oembed_ tragen echtes iframe-HTML, _oembed_time_
// einen Zeitstempel — beide sind wertverschieden von '{{unknown}}' und bleiben
// unberuehrt. Ergebnis: fuer remote-gefetchte Embeds entsteht GAR KEINE Zeile
// (weder Inhalt noch {{unknown}}) — byte-gleich zum fetch-losen Kanon.
$wpb_block_oembed_unknown = static function ( $check, $object_id, $meta_key, $meta_value ) {
	if ( is_string( $meta_key ) && 0 === strpos( $meta_key, '_oembed_' ) && '{{unknown}}' === $meta_value ) {
		return false; // Schreibvorgang kurzschliessen, bevor die Zeile entsteht.
	}
	return $check;
};
add_filter( 'add_post_metadata', $wpb_block_oembed_unknown, 1, 4 );
add_filter( 'update_post_metadata', $wpb_block_oembed_unknown, 1, 4 );
