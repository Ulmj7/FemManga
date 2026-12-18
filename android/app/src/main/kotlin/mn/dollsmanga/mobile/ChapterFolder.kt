package mn.dollsmanga.mobile

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File
import java.util.Locale
import java.util.UUID

internal class ChapterFolder(private val context: Context) {
    private data class Page(val id: String, val name: String, val number: Int)

    fun copy(tree: Uri): Map<String, Any> {
        val resolver = context.contentResolver
        val documentId = DocumentsContract.getTreeDocumentId(tree)
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, documentId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        val pages = mutableListOf<Page>()
        val entries = resolver.query(children, columns, null, null, null)
            ?: error("Could not read the chapter folder.")
        entries.use {
            while (it.moveToNext()) {
                if (it.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR) continue
                val name = it.getString(1) ?: continue
                val extension = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
                if (extension !in extensions || name.startsWith('.')) continue
                val stem = name.substringBeforeLast('.')
                val number = stem.takeIf { value -> value.all { digit -> digit in '0'..'9' } }
                    ?.toIntOrNull()
                require(number != null) { "Give each page a number, such as 0.jpg or 1.png. Check $name." }
                pages.add(Page(it.getString(0), name, number))
                require(pages.size <= maxPages) { "A chapter can contain up to $maxPages pages." }
            }
        }
        require(pages.isNotEmpty()) { "This folder has no JPEG, PNG, or WebP pages." }
        pages.sortBy { it.number }
        val first = pages.first().number
        require(first == 0 || first == 1) { "Start page filenames at 0 or 1." }
        pages.forEachIndexed { index, page ->
            require(page.number == first + index) {
                "Check ${page.name}. Expected page number ${first + index}, with no gaps or duplicates."
            }
        }

        val staged = File(context.cacheDir, "chapter-${UUID.randomUUID()}")
        check(staged.mkdir()) { "Could not prepare the chapter folder." }
        try {
            var total = 0L
            val buffer = ByteArray(64 * 1024)
            val files = pages.map { page ->
                val uri = DocumentsContract.buildDocumentUriUsingTree(tree, page.id)
                val file = File(staged, page.number.toString())
                val source = resolver.openInputStream(uri)
                    ?: error("Could not open ${page.name}.")
                source.use { input ->
                    file.outputStream().use { output ->
                        while (true) {
                            val read = input.read(buffer)
                            if (read == -1) break
                            total += read
                            require(total <= maxBytes) { "Chapter images cannot exceed 500 MiB." }
                            output.write(buffer, 0, read)
                        }
                    }
                }
                require(file.length() > 0) { "${page.name} is empty." }
                mapOf("path" to file.absolutePath, "name" to page.name)
            }
            return mapOf("path" to staged.absolutePath, "files" to files)
        } catch (error: Exception) {
            staged.deleteRecursively()
            throw error
        }
    }

    companion object {
        private val extensions = setOf("jpg", "jpeg", "png", "webp")
        private const val maxPages = 500
        private const val maxBytes = 500L * 1024 * 1024
    }
}
