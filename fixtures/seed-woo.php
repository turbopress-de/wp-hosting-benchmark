<?php
/**
 * Deterministischer WooCommerce-Seed fuer wp-hosting-benchmark.
 *
 *   wp eval-file seed-woo.php <produkte> <bestellungen> <seed-datum>
 *
 * Warum PHP statt `wp wc product create` in einer Shell-Schleife:
 *
 * 1. Die WooCommerce-CLI kennt bei `product create` kein --date_created. Ohne
 *    festes Datum bekaeme jede Installation andere Anlagezeitpunkte und die
 *    Dump-Checksumme waere zwischen den vier Hostern nie gleich.
 * 2. Ein Aufruf pro Artikel bedeutet 160 Container-Starts bzw. 160
 *    SSH-Verbindungen. Hier laeuft alles in einem einzigen Prozess.
 *
 * Keine Zufallswerte: Titel, SKU, Preis, Kategorie und Menge haengen
 * ausschliesslich vom Index ab.
 */

if ( ! class_exists( 'WooCommerce' ) ) {
	WP_CLI::error( 'WooCommerce ist nicht aktiv — Seed abgebrochen.' );
}

/*
 * Zweite Absicherung gegen Mailversand.
 *
 * Eigentlich erledigt das mu-plugin mu-disable-mail.php, das provision.sh vor
 * jeder Inhaltserzeugung installiert. Der Seed ist aber der mit Abstand
 * mailintensivste Codepfad — jede auf "completed" gesetzte Bestellung loest
 * eine Kundenmail aus, bei 200 Bestellungen und vier Zielen waeren das 800
 * Zustellversuche pro Durchgang. Fuer eine Nebenwirkung, die nach draussen
 * geht, ist eine zweite Sicherung die Zeile wert.
 */
add_filter( 'pre_wp_mail', '__return_true', PHP_INT_MAX );

$n_products = isset( $args[0] ) ? (int) $args[0] : 0;
$n_orders   = isset( $args[1] ) ? (int) $args[1] : 0;
$seed_date  = isset( $args[2] ) ? $args[2] : '2026-01-01 00:00:00';

if ( $n_products < 1 ) {
	WP_CLI::error( 'Produktanzahl muss groesser als 0 sein.' );
}

$slugs = array( 'zubehoer', 'buero', 'elektronik', 'garten', 'kueche', 'sport' );

$cat_ids = array();
foreach ( $slugs as $slug ) {
	$existing = term_exists( $slug, 'product_cat' );
	if ( $existing ) {
		$cat_ids[ $slug ] = (int) $existing['term_id'];
		continue;
	}
	$created = wp_insert_term( ucfirst( $slug ), 'product_cat', array( 'slug' => $slug ) );
	if ( is_wp_error( $created ) ) {
		WP_CLI::error( 'Kategorie ' . $slug . ': ' . $created->get_error_message() );
	}
	$cat_ids[ $slug ] = (int) $created['term_id'];
}

$product_ids = array();
for ( $i = 1; $i <= $n_products; $i++ ) {
	$slug = $slugs[ ( $i - 1 ) % count( $slugs ) ];

	$product = new WC_Product_Simple();
	$product->set_name( sprintf( 'Benchmark Produkt %04d', $i ) );
	$product->set_sku( sprintf( 'BM-%04d', $i ) );
	// Preis rein aus dem Index abgeleitet — reproduzierbar, aber breit gestreut.
	$product->set_regular_price( number_format( 4.95 + ( ( $i * 137 ) % 9500 ) / 100, 2, '.', '' ) );
	$product->set_manage_stock( true );
	$product->set_stock_quantity( 100 );
	$product->set_status( 'publish' );
	$product->set_description( sprintf( 'Deterministischer Seed-Artikel %d fuer wp-hosting-benchmark.', $i ) );
	$product->set_short_description( sprintf( 'Seed-Artikel %d.', $i ) );
	$product->set_category_ids( array( $cat_ids[ $slug ] ) );
	$product->set_date_created( $seed_date );
	$product->set_date_modified( $seed_date );

	$product_ids[ $i ] = $product->save();
}
WP_CLI::log( sprintf( '%d Produkte angelegt.', count( $product_ids ) ) );

$order_count = 0;
for ( $o = 1; $o <= $n_orders; $o++ ) {
	$index    = ( ( $o * 7 ) % $n_products ) + 1;
	$product  = wc_get_product( $product_ids[ $index ] );
	$quantity = ( $o % 3 ) + 1;

	$order = new WC_Order();
	$order->add_product( $product, $quantity );
	$order->set_address(
		array(
			'first_name' => 'Seed',
			'last_name'  => 'Kunde',
			'email'      => 'seed@example.invalid',
			'address_1'  => 'Teststrasse 1',
			'city'       => 'Berlin',
			'postcode'   => '10115',
			'country'    => 'DE',
		),
		'billing'
	);
	// WooCommerce erzeugt den order_key sonst per wp_generate_password() —
	// echter Zufall, der jede Installation unterscheidbar machen wuerde.
	$order->set_order_key( sprintf( 'wc_order_seed%04d', $o ) );
	$order->calculate_totals();
	$order->set_status( 'completed' );
	$order->set_date_created( $seed_date );
	$order->set_date_modified( $seed_date );
	$order->save();
	$order_count++;
}
WP_CLI::log( sprintf( '%d Bestellungen angelegt.', $order_count ) );
