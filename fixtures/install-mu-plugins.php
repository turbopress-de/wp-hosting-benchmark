<?php
/**
 * Legt die mu-plugins dieses Benchmarks an.
 *
 *   wp eval-file install-mu-plugins.php
 *
 * Bewusst als PHP und nicht als Shell-Kopierbefehl: so ist der Weg fuer die
 * Docker-Fixture und fuer SSH-Ziele derselbe, ohne kind-spezifischen Code.
 */

$dir = defined( 'WPMU_PLUGIN_DIR' ) ? WPMU_PLUGIN_DIR : WP_CONTENT_DIR . '/mu-plugins';

if ( ! is_dir( $dir ) && ! wp_mkdir_p( $dir ) ) {
	WP_CLI::error( 'mu-plugins-Verzeichnis nicht anlegbar: ' . $dir );
}

$sources = array( 'mu-disable-mail.php', 'mu-nav-fallback-gate.php', 'mu-disable-oembed-fetch.php' );

foreach ( $sources as $name ) {
	$src = __DIR__ . '/' . $name;
	if ( ! is_readable( $src ) ) {
		WP_CLI::error( 'Quelldatei fehlt: ' . $src );
	}
	$target = $dir . '/' . $name;
	if ( ! copy( $src, $target ) ) {
		WP_CLI::error( 'Konnte nicht kopieren: ' . $target );
	}
	WP_CLI::log( 'mu-plugin installiert: ' . $name );
}

// Nicht nur kopiert, sondern auch wirksam? Der Filter greift erst im naechsten
// Request; hier wird deshalb nur die Datei geprueft.
foreach ( $sources as $name ) {
	if ( ! is_readable( $dir . '/' . $name ) ) {
		WP_CLI::error( 'mu-plugin nicht lesbar nach dem Kopieren: ' . $name );
	}
}
