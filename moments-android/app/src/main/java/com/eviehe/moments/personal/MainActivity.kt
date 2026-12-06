package com.eviehe.moments.personal

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

private val Ivory = Color(0xFFFEFDFA)
private val Ink = Color(0xFF373531)
private val Accent = Color(0xFF735038)

data class JournalUi(val selected: LocalDate? = null, val text: String = "",
                     val loading: Boolean = false, val saving: Boolean = false,
                     val failed: Boolean = false, val loadFailed: Boolean = false)

class JournalModel(application: android.app.Application) : AndroidViewModel(application) {
    private val dao = JournalDatabase.open(application).journal()
    val keys = dao.keys()
    var state by mutableStateOf(JournalUi()); private set
    private var generation = 0L
    fun open(day: LocalDate) {
        if (state.saving || state.selected != null && !state.loadFailed) return
        val request = ++generation
        state = JournalUi(selected=day, loading=true)
        viewModelScope.launch {
            try {
                val value=dao.page(day.toString())
                if (generation==request) state=JournalUi(selected=day,text=value?.primaryNote.orEmpty())
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { if (generation==request) state=JournalUi(selected=day,loadFailed=true) }
        }
    }
    fun edit(value: String) { if (!state.loading && !state.saving && !state.loadFailed) state=state.copy(text=value,failed=false) }
    fun close() {
        val snapshot=state
        val day=snapshot.selected ?: return
        if (snapshot.saving) return
        if (snapshot.loading || snapshot.loadFailed) { generation++; state=JournalUi(); return }
        state=snapshot.copy(saving=true,failed=false)
        viewModelScope.launch {
            try {
                dao.savePrimaryNote(day.toString(),snapshot.text)
                state=JournalUi()
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { state=snapshot.copy(saving=false,failed=true) }
        }
    }
}
class MainActivity : ComponentActivity() {
    private val model: JournalModel by viewModels()
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MaterialTheme(colorScheme=lightColorScheme(primary=Accent,background=Ivory,surface=Ivory,onSurface=Ink,onBackground=Ink)) {
                JournalScreen(model)
            }
        }
    }
}
@Composable
private fun JournalScreen(model: JournalModel) {
    var month by remember { mutableStateOf(YearMonth.now()) }
    val state=model.state
    var capture by remember { mutableStateOf(false) }
    val keys by model.keys.collectAsState(initial=emptyList())
    BackHandler(enabled=state.selected!=null && !capture) { model.close() }
    Column(Modifier.fillMaxSize().background(Ivory).safeDrawingPadding().imePadding().padding(horizontal=24.dp)) {
        if (capture && state.selected!=null) {
            PhotoCapturePanel(state.selected.toString(),onClose={capture=false},onSaved={capture=false})
        } else if (state.selected!=null) {
            val day=state.selected
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.SpaceBetween) {
                TextButton(onClick=model::close,enabled=!state.saving) { Text(stringResource(R.string.back)) }
                Text(day.format(DateTimeFormatter.ofPattern("MMM d, yyyy",Locale.ENGLISH)),fontFamily=FontFamily.Serif)
                TextButton(onClick=model::close,enabled=!state.saving && !state.loading && !state.loadFailed) {
                    Text(stringResource(if(state.saving) R.string.saving else R.string.save))
                }
            }
            when {
                state.loading -> Text(stringResource(R.string.loading))
                state.loadFailed -> {
                    Text(stringResource(R.string.load_failed))
                    TextButton(onClick={ model.open(day) }) { Text(stringResource(R.string.retry)) }
                }
                else -> {
                    if(state.failed) Text(stringResource(R.string.save_failed),color=MaterialTheme.colorScheme.error)
                    TextButton(onClick={capture=true},enabled=!state.saving){Text("Add photo")}
                    PageMedia(day.toString())
                    val label=stringResource(R.string.note_accessibility)
                    BasicTextField(value=state.text,onValueChange=model::edit,enabled=!state.saving,
                        textStyle=TextStyle(color=Ink,fontSize=18.sp,lineHeight=27.sp),
                        cursorBrush=SolidColor(Accent),
                        modifier=Modifier.fillMaxWidth().weight(1f).background(Color.White)
                            .padding(20.dp).testTag("journal-text").semantics { contentDescription=label })
                }
            }
        } else {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                Spacer(Modifier.height(24.dp))
                Text(stringResource(R.string.journal),fontSize=32.sp,fontFamily=FontFamily.Serif,color=Ink)
                Spacer(Modifier.height(16.dp))
                Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.SpaceBetween) {
                    val prev=stringResource(R.string.previous_month); val next=stringResource(R.string.next_month)
                    TextButton(onClick={month=month.minusMonths(1)},modifier=Modifier.semantics{contentDescription=prev}) { Text("‹",fontSize=24.sp) }
                    Text(month.format(DateTimeFormatter.ofPattern("MMMM yyyy",Locale.ENGLISH)),fontSize=18.sp)
                    TextButton(onClick={month=month.plusMonths(1)},modifier=Modifier.semantics{contentDescription=next}) { Text("›",fontSize=24.sp) }
                }
                Row(Modifier.fillMaxWidth()) {
                    listOf("S","M","T","W","T","F","S").forEach { Text(it,Modifier.weight(1f).padding(vertical=8.dp),textAlign=androidx.compose.ui.text.style.TextAlign.Center,color=Ink) }
                }
                val offset=month.atDay(1).dayOfWeek.value%7
                repeat(6) { row ->
                    Row(Modifier.fillMaxWidth()) {
                        repeat(7) { col ->
                            val number=row*7+col-offset+1
                            if(number in 1..month.lengthOfMonth()) {
                                val day=month.atDay(number)
                                val available=day<=LocalDate.now()
                                Column(Modifier.weight(1f).height(52.dp)
                                    .then(if(available) Modifier.testTag("day-$day").clickable { model.open(day) } else Modifier),
                                    horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) {
                                    Text(number.toString(),color=if(available) Ink else Ink.copy(alpha=.35f))
                                    if(day.toString() in keys) Canvas(Modifier.size(5.dp)) { drawCircle(Accent) }
                                }
                            } else Spacer(Modifier.weight(1f).height(52.dp))
                        }
                    }
                }
            }
            TextButton(onClick={model.open(LocalDate.now())},modifier=Modifier.align(Alignment.CenterHorizontally).testTag("today")) {
                Text(stringResource(R.string.today))
            }
        }
    }
}
