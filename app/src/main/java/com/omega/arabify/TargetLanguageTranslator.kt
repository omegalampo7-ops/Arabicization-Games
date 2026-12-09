package com.omega.arabify

import android.content.Context
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions
import kotlinx.coroutines.tasks.await

/**
 * English -> one target language through ML Kit, for locale slots in
 * languages other than Arabic. Unlike the Arabic path there is no bundled
 * engine, no glossary and no shaping: this exists to measure what the plain
 * ML Kit models actually deliver for Latin-script targets.
 */
internal class TargetLanguageTranslator(context: Context, val targetLanguage: String) {

    private val translator: Translator = Translation.getClient(
        TranslatorOptions.Builder()
            .setSourceLanguage(TranslateLanguage.ENGLISH)
            .setTargetLanguage(targetLanguage)
            .build()
    )

    /** Downloads the on-device model; fails loudly when the emulator cannot get it. */
    suspend fun prepare(requireWifi: Boolean = false) {
        val builder = DownloadConditions.Builder()
        if (requireWifi) builder.requireWifi()
        translator.downloadModelIfNeeded(builder.build()).await()
    }

    suspend fun translate(text: String): String {
        require(text.isNotBlank()) { "empty source text" }
        return translator.translate(text).await()
    }

    fun close() {
        translator.close()
    }

    companion object {
        /** Unciv's own file/registry keys for the two targets measured so far. */
        fun slotFileNameFor(targetLanguage: String): String = when (targetLanguage) {
            "tr" -> "Turkish.properties"
            "es" -> "Spanish.properties"
            else -> error("no locale slot name mapped for $targetLanguage")
        }

        /** Unciv's display name, used for GameSettings.json and the system locale. */
        fun displayNameFor(targetLanguage: String): String = when (targetLanguage) {
            "tr" -> "Türkçe"
            "es" -> "Español"
            else -> error("no display name mapped for $targetLanguage")
        }

        fun systemLocaleFor(targetLanguage: String): String = when (targetLanguage) {
            "tr" -> "tr-TR"
            "es" -> "es-ES"
            else -> error("no system locale mapped for $targetLanguage")
        }
    }
}
