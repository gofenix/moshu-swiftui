package com.codeword.moshu.android

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.coroutines.coroutineContext

enum class Tab(val label: String, val icon: String) {
    Learn("单词", "menu_book_outlined"),
    Reading("阅读", "article_outlined"),
    Statistics("图表", "insert_chart_outlined"),
    Books("词书", "library_books_outlined"),
    Settings("设置", "settings_outlined"),
}

data class StudyFrame(
    val current: Question? = null,
    val index: Int = 0,
    val size: Int = 0,
    val wrong: Boolean = false,
    val previous: Word? = null,
    val next: Word? = null,
)

class MoshuModel(application: Application) : AndroidViewModel(application) {
    private val storage = StateStore(application.filesDir)
    private val secrets = SecretStore(application)
    private val catalog = Catalog(application.assets)
    private val audio = Audio(application, viewModelScope)
    private val reader = ReadingClient()
    private var loadBook: Job? = null
    private var session: StudySession? = null
    private var writable = true
    private var generation = 0
    private val statisticsCache = StudyStatisticsCache()
    internal fun statistics() = statisticsCache.get(state, now())

    var state by mutableStateOf(UserState()); private set
    var tab by mutableStateOf(Tab.Learn); private set
    var books by mutableStateOf<List<Book>>(emptyList()); private set
    var book by mutableStateOf<Book?>(null); private set
    var study by mutableStateOf(StudyFrame()); private set
    var loading by mutableStateOf(true); private set
    var notice by mutableStateOf<String?>(null); private set
    var error by mutableStateOf<String?>(null); private set
    var keyMask by mutableStateOf(""); private set
    val aiConfigured get() = state.ai.baseURL.isNotBlank() && state.ai.model.isNotBlank() && (state.ai.local || keyMask.isNotEmpty())

    init {
        viewModelScope.launch {
            try {
                val loaded = withContext(Dispatchers.IO) {
                    try { storage.load() }
                    catch (_: Exception) { null }
                }
                if (loaded == null) {
                    writable = false
                    error = "无法读取学习数据。为保护原文件，写入已暂停。"
                } else {
                    state = loaded.state
                    if (loaded.quarantined != null) {
                        notice = "损坏的数据已隔离为 .corrupted 文件，原始字节已保留。当前使用空数据，可从设置导入备份。"
                    }
                }
                val today = localDay().toString()
                if (writable) commit(state.copy(openCounts = state.openCounts + (today to (state.openCounts.getOrDefault(today, 0) + 1))))
                val initial = withContext(Dispatchers.IO) {
                    val all = catalog.books
                    val selected = all.firstOrNull { it.id == state.selectedVocabId } ?: all.first()
                    Triple(all, selected, StudySession(catalog.words(selected.id), state, now()))
                }
                books = initial.first
                book = initial.second
                session = initial.third
                updateMask()
                publish(play = true)
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { error = "无法读取词库，请重新安装完整应用包。" }
            finally { loading = false }
        }
    }

    fun selectTab(value: Tab) {
        if (tab == value) return
        audio.stop()
        tab = value
        if (value == Tab.Learn && study.current == null && !loading) rebuild()
    }

    fun selectBook(selected: Book) {
        loadBook?.cancel()
        loading = true
        audio.stop()
        loadBook = viewModelScope.launch {
            try {
                val data = withContext(Dispatchers.IO) { catalog.words(selected.id) }
                val updated = state.copy(selectedVocabId = selected.id)
                val next = withContext(Dispatchers.Default) { StudySession(data, updated, now()) }
                if (commit(state.copy(selectedVocabId = selected.id))) {
                    book = selected
                    session = next
                    tab = Tab.Learn
                    publish(play = true)
                }
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { error = "无法读取该词书。" }
            finally { if (coroutineContext[kotlinx.coroutines.Job]?.isActive == true) loading = false }
        }
    }

    private fun rebuild() {
        val selected = book ?: return
        selectBook(selected)
    }

    fun setPreferences(value: Preferences) {
        if (commit(state.copy(preferences = value))) {
            session?.preferencesChanged(state, now())
            publish()
        }
    }

    fun answer(quality: Int, objective: Boolean = true, question: Question) {
        val active = session ?: return
        if (loading || active.current?.id != question.id) return
        if (active.answer(quality, objective, state, now(), ::commit)) publish(play = !active.wrong)
    }

    fun swipe(advance: Boolean, question: Question) {
        val active = session ?: return
        if (loading || active.current?.id != question.id) return
        if (advance) answer(swipeQuality(now() - active.startedAt, state.reviews[question.word.id]), false, question)
        else {
            active.back(state, now())
            publish(play = true)
        }
    }

    fun continueAfterWrong() {
        session?.continueAfterWrong(state, now())
        publish(play = true)
    }

    fun favorite(word: Word) {
        val old = state.favorites
        commit(state.copy(favorites = if (word.id in old) old - word.id else old + word.id))
    }

    fun remove(word: Word) {
        if (commit(state.copy(removed = state.removed + word.id))) {
            session?.removed(state, now())
            publish(play = true)
        }
    }

    fun clearLearning() {
        try {
            storage.backup()
            if (commit(state.copy(
                    reviews = emptyMap(), activity = emptyMap(), favorites = emptySet(), removed = emptySet(),
                    openCounts = emptyMap(), studyMinutes = emptyMap(), articles = emptyList(),
                ))) {
                generation++
                postNotice("学习数据已清理")
                val currentBook = book ?: return
                loadBook?.cancel()
                loading = true
                loadBook = viewModelScope.launch {
                    val snapshot = state
                    try {
                        session = withContext(Dispatchers.IO) { StudySession(catalog.words(currentBook.id), snapshot, now()) }
                        publish()
                    } catch (e: CancellationException) { throw e }
                    catch (_: Exception) { error = "无法重新加载词书。" }
                    finally { if (coroutineContext[kotlinx.coroutines.Job]?.isActive == true) loading = false }
                }
            }
        } catch (_: Exception) { error = "清理失败，未清理数据。" }
    }

    fun speak(word: Word) = audio.speak(word.word, state.accent)
    fun readAloud(text: String) = audio.speak(text, "us", system = true)
    fun stopAudio() = audio.stop()
    fun dismissError() { error = null }
    fun postNotice(text: String?) { notice = text }

    suspend fun example(word: Word): Cue? = withContext(Dispatchers.IO) {
        catalog.example(book?.id.orEmpty(), word)
    }

    suspend fun candidates(): List<Word> {
        val snapshot = state
        val now = now()
        val today = localDay(now)
        return withContext(Dispatchers.IO) {
            val entries = snapshot.reviews.values.filter { it.lastReviewedAt != null && it.wordId !in snapshot.removed }
                .sortedWith(compareBy<Review> { (it.dueAt ?: Long.MAX_VALUE) > now }
                    .thenBy { if ((it.dueAt ?: Long.MAX_VALUE) <= now) it.dueAt else null }
                    .thenBy { localDay(it.lastReviewedAt!!) != today }
                    .thenByDescending { it.lastReviewedAt }.thenBy { it.wordId })
                .take(24)
            val known = catalog.books.map { it.id }.toSet()
            val indexes = mutableMapOf<String, Map<String, Word>>()
            entries.mapNotNull { item ->
                val id = vocabId(item.wordId)
                if (id !in known) null else indexes.getOrPut(id) { catalog.words(id).associateBy { it.id } }[item.wordId]
            }
        }
    }

    suspend fun savedSecret(): String = withContext(Dispatchers.IO) { secrets.get(state.ai.baseURL) }

    suspend fun verifyAndSave(config: AiSettings, key: String): Boolean {
        val secret = credentialForVerify(config.baseURL, key)
        if (!config.local && secret.isEmpty()) return false
        reader.verify(config, secret)
        coroutineContext.ensureActive()
        val original = if (config.local) "" else secrets.get(config.baseURL)
        if (!config.local) secrets.put(config.baseURL, secret)
        if (!commit(state.copy(ai = config))) {
            if (!config.local) secrets.put(config.baseURL, original)
            return false
        }
        updateMask()
        return true
    }

    fun clearAi(): Boolean {
        val previous = state.ai
        if (!commit(state.copy(ai = AiSettings()))) return false
        return try {
            secrets.clear()
            keyMask = ""
            true
        } catch (_: Exception) {
            commit(state.copy(ai = previous))
            error = "清空失败，原配置未改变。"
            false
        }
    }

    suspend fun generate(words: List<Word>): Article {
        val selected = checkNotNull(book)
        val snapshot = state.ai
        val version = generation
        val secret = withContext(Dispatchers.IO) { secrets.get(snapshot.baseURL) }
        val article = reader.generate(snapshot, secret, words, selected)
        coroutineContext.ensureActive()
        check(generation == version && state.ai == snapshot) { "学习数据已更新，请重新选择目标词。" }
        check(commit(state.copy(articles = (listOf(article) + state.articles).take(20)))) { "文章保存失败，请重试。" }
        return article
    }

    private fun updateMask() {
        keyMask = if (!secrets.contains(state.ai.baseURL)) "" else runCatching {
            val secret = secrets.get(state.ai.baseURL)
            if (secret.length > 8) secret.take(4) + "••••" + secret.takeLast(4) else "••••••••"
        }.getOrDefault("")
    }

    private fun commit(value: UserState): Boolean {
        if (!writable) { error = "数据保护模式下不能写入。"; return false }
        return try { storage.save(value); state = value; true }
        catch (_: Exception) { error = "保存失败，本次操作未提交。"; false }
    }

    private fun publish(play: Boolean = false) {
        val queue = session
        study = if (queue == null) StudyFrame() else StudyFrame(queue.current, queue.index, queue.size, queue.wrong, queue.previous, queue.next)
        if (play) {
            audio.stop()
            if (tab == Tab.Learn) study.current?.word?.let(::speak)
        }
    }

    override fun onCleared() { audio.close() }
}

private fun now() = System.currentTimeMillis()
