package com.lazersport.dragonbowling;

import android.app.Activity;
import android.os.Bundle;

/**
 * PERMISSÃO DO ARDUINO UMA VEZ SÓ - E VALE DEPOIS DE DESLIGAR (o mesmo
 * método do Strike Kids, StrikeArduinoAtivo).
 *
 * Com o filtro res/xml/dragon_usb_arduino.xml, a janela do Android mostra
 * "Usar por padrão" / "Sempre": marcada uma vez, cada vez que o Arduino
 * aparece no USB o próprio Android DÁ A PERMISSÃO ao jogo e abre esta tela.
 *
 * directBootAware (manifesto): o Arduino que já está ligado quando a TV Box
 * liga é visto pelo Android bem no começo do boot, antes de o usuário ser
 * "destravado" (Android 7+). Nesse instante o Android só enxerga as telas
 * directBootAware: sem isso ele não achava quem tinha o "Sempre", não dava
 * a permissão, e o jogo ficava sem o Arduino até tirar e pôr o cabo.
 *
 * SÓ A PERMISSÃO: esta tela não abre o jogo (quem abre é a tela inicial, o
 * aviso de "ligou" e o guarda). Só fecha.
 */
public class DragonArduinoAtivo extends Activity {
	@Override
	protected void onCreate(Bundle estado) {
		super.onCreate(estado);
		finish();
	}
}
