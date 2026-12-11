package com.nudge.app

import android.Manifest
import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.text.format.DateFormat
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.semantics.Role
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.app.NotificationManagerCompat
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class MainActivity : ComponentActivity() {
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        val focusAdd = intent.getBooleanExtra("focus_add", false)
        setContent { NudgeTheme { NudgeScreen(tick, focusAdd) } }
    }

    override fun onResume() {
        super.onResume()
        tick++
    }
}

private val zone: ZoneId get() = ZoneId.systemDefault()
private fun dateOf(ms: Long): LocalDate = Instant.ofEpochMilli(ms).atZone(zone).toLocalDate()
private fun roundUp5(ms: Long): Long = (ms / 300_000 + 1) * 300_000
private fun todayAt(hour: Int): Long =
    LocalDate.now().atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()
private fun tomorrowAt(hour: Int): Long =
    LocalDate.now().plusDays(1).atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()

@Composable
fun NudgeScreen(tick: Int, focusAdd: Boolean) {
    val ctx = LocalContext.current
    val focus = LocalFocusManager.current
    val focusReq = remember { FocusRequester() }

    var tasks by remember { mutableStateOf(TaskStore.all(ctx)) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var pinned by remember { mutableStateOf(TaskStore.isPinned(ctx)) }
    var notifOk by remember { mutableStateOf(NotificationManagerCompat.from(ctx).areNotificationsEnabled()) }

    var text by rememberSaveable { mutableStateOf("") }
    var due by rememberSaveable { mutableStateOf(roundUp5(System.currentTimeMillis() + 3_600_000L)) }
    var preset by rememberSaveable { mutableStateOf("1h") }
    var repeat by rememberSaveable { mutableStateOf(false) }
    var lastDeleted by remember { mutableStateOf<Task?>(null) }
    var editing by remember { mutableStateOf<Task?>(null) }

    LaunchedEffect(tick) {
        tasks = TaskStore.all(ctx)
        now = System.currentTimeMillis()
        notifOk = NotificationManagerCompat.from(ctx).areNotificationsEnabled()
    }
    LaunchedEffect(Unit) {
        while (true) {
            delay(30_000)
            now = System.currentTimeMillis()
        }
    }
    LaunchedEffect(Unit) { if (focusAdd) focusReq.requestFocus() }
    LaunchedEffect(lastDeleted) {
        if (lastDeleted != null) {
            delay(5_000)
            lastDeleted = null
        }
    }

    val permLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        notifOk = granted
        if (granted) Surfaces.refresh(ctx)
    }
    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33 && !notifOk) permLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    fun changed() {
        tasks = TaskStore.all(ctx)
        now = System.currentTimeMillis()
        Surfaces.refresh(ctx)
    }

    fun resetComposer() {
        text = ""; repeat = false; editing = null
        due = roundUp5(System.currentTimeMillis() + 3_600_000L); preset = "1h"
        focus.clearFocus()
    }

    fun submit() {
        val title = text.trim()
        if (title.isEmpty()) return
        val e = editing
        if (e == null) TaskActions.add(ctx, title, due, repeat)
        else TaskActions.update(ctx, e.copy(title = title, dueAt = due, repeatDaily = repeat))
        resetComposer()
        changed()
    }

    fun pickCustom() {
        val base = Instant.ofEpochMilli(due).atZone(zone)
        DatePickerDialog(
            ctx,
            { _, y, m, d ->
                TimePickerDialog(
                    ctx,
                    { _, h, min ->
                        due = LocalDateTime.of(y, m + 1, d, h, min).atZone(zone).toInstant().toEpochMilli()
                        preset = "custom"
                    },
                    base.hour, base.minute, DateFormat.is24HourFormat(ctx),
                ).show()
            },
            base.year, base.monthValue - 1, base.dayOfMonth,
        ).show()
    }

    // ---- data shaping -------------------------------------------------------
    val active = tasks.filter { !it.done }.sortedBy { it.dueAt }
    val doneList = tasks.filter { it.done }.sortedByDescending { it.doneAt }
    val sections = buildList {
        val late = active.filter { it.dueAt < now }
        if (late.isNotEmpty()) add("Overdue" to late)
        active.filter { it.dueAt >= now }.groupBy { dateOf(it.dueAt) }.forEach { (_, list) ->
            add(Fmt.day(list.first().dueAt, now) to list)
        }
    }

    val today = LocalDate.now()
    val doneToday = doneList.count { it.doneAt > 0 && dateOf(it.doneAt) == today }
    val leftToday = active.count { dateOf(it.dueAt) <= today }

    Column(
        Modifier.fillMaxSize()
            .background(Brush.verticalGradient(listOf(Palette.bgTop, Palette.bg), endY = 1100f))
            .statusBarsPadding()
    ) {
        Header(now, doneToday, leftToday, pinned) {
            pinned = it
            TaskStore.setPinned(ctx, it)
            Surfaces.refresh(ctx)
        }
        if (!notifOk) {
            Text(
                "Notifications are off, so reminders can't ring. Tap to fix.",
                color = Palette.warn, fontSize = 13.sp,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp)
                    .fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(Palette.card)
                    .clickable {
                        ctx.startActivity(
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
                        )
                    }.padding(12.dp),
            )
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 8.dp)) {
            sections.forEach { (label, list) ->
                item(key = "h$label") { SectionHeader(label, label == "Overdue") }
                itemsIndexed(list, key = { _, t -> t.id }) { i, t ->
                    TimelineRow(
                        t, now, modifier = Modifier.animateItem(), first = i == 0, last = i == list.lastIndex,
                        onDone = { TaskActions.complete(ctx, t.id); changed() },
                        onEdit = {
                            editing = t; text = t.title; due = t.dueAt; repeat = t.repeatDaily; preset = "custom"
                            focusReq.requestFocus()
                        },
                        onDelete = { lastDeleted = t; TaskActions.delete(ctx, t.id); changed() },
                    )
                }
            }
            if (active.isEmpty()) {
                item(key = "empty") {
                    Column(Modifier.padding(vertical = 48.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                        Box(Modifier.size(64.dp).clip(CircleShape).background(Palette.mint.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.Check, null, tint = Palette.mint, modifier = Modifier.size(32.dp))
                        }
                        Spacer(Modifier.height(10.dp))
                        Text("You're all clear", color = Palette.text, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        Text("Add a task below and it will ring when it's due.", color = Palette.sub, fontSize = 14.sp)
                    }
                }
            }
            if (doneList.isNotEmpty()) {
                item(key = "done_h") {
                    Row(Modifier.fillMaxWidth().padding(top = 20.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("DONE", color = Palette.sub, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        Text(
                            "Clear", color = Palette.accent, fontSize = 13.sp,
                            modifier = Modifier.clickable { TaskActions.clearDone(ctx); changed() }.padding(4.dp),
                        )
                    }
                }
                items(doneList, key = { it.id }) { t ->
                    Row(
                        Modifier.fillMaxWidth().padding(vertical = 5.dp).clickable { TaskActions.reopen(ctx, t.id); changed() },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(22.dp).clip(CircleShape).background(Palette.mint), contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.Check, null, tint = Palette.bg, modifier = Modifier.size(14.dp))
                        }
                        Spacer(Modifier.width(12.dp))
                        Text(t.title, color = Palette.sub, fontSize = 14.sp, textDecoration = TextDecoration.LineThrough)
                    }
                }
            }
        }
        lastDeleted?.let { gone ->
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
                    .clip(RoundedCornerShape(14.dp)).background(Palette.cardHi)
                    .padding(start = 16.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Deleted \"${gone.title}\"", color = Palette.text, fontSize = 14.sp, maxLines = 1, modifier = Modifier.weight(1f))
                Text(
                    "UNDO", color = Palette.accent, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.clickable(role = Role.Button) {
                        TaskActions.update(ctx, gone)
                        lastDeleted = null
                        changed()
                    }.padding(horizontal = 14.dp, vertical = 14.dp),
                )
            }
        }
        Composer(
            text = text, onText = { text = it },
            due = due, now = now, preset = preset, repeat = repeat, editing = editing != null,
            focusRequester = focusReq,
            onPreset = { p, ms -> preset = p; due = ms },
            onPick = { pickCustom() },
            onRepeat = { repeat = !repeat },
            onSubmit = { submit() },
            onCancelEdit = { resetComposer() },
        )
    }
}

@Composable
private fun Header(now: Long, doneToday: Int, leftToday: Int, pinned: Boolean, onPinned: (Boolean) -> Unit) {
    val hour = java.time.LocalDateTime.now().hour
    val greet = when {
        hour < 5 -> "Still up?"
        hour < 12 -> "Good morning"
        hour < 17 -> "Good afternoon"
        else -> "Good evening"
    }
    val total = doneToday + leftToday
    val target = if (total == 0) 1f else doneToday.toFloat() / total
    val progress by animateFloatAsState(target, label = "progress")

    Column(Modifier.fillMaxWidth().padding(start = 20.dp, end = 16.dp, top = 14.dp, bottom = 6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    java.time.format.DateTimeFormatter.ofPattern("EEEE, d MMMM").format(LocalDate.now()).uppercase(),
                    color = Palette.sub, fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp,
                )
                Text(greet, color = Palette.text, fontSize = 30.sp, fontWeight = FontWeight.Bold)
            }
            Row(
                Modifier.clip(RoundedCornerShape(50)).background(Palette.card.copy(alpha = 0.8f))
                    .border(1.dp, Color.White.copy(alpha = 0.06f), RoundedCornerShape(50))
                    .padding(start = 12.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Default.Lock, "Pin to lock screen", tint = if (pinned) Palette.accent else Palette.sub, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(6.dp))
                Switch(checked = pinned, onCheckedChange = onPinned, colors = SwitchDefaults.colors(checkedTrackColor = Palette.accent))
            }
        }
        Spacer(Modifier.height(14.dp))
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp))
                .background(Brush.linearGradient(listOf(Palette.accent.copy(alpha = 0.30f), Palette.accent2.copy(alpha = 0.10f))))
                .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(60.dp), contentAlignment = Alignment.Center) {
                Canvas(Modifier.fillMaxSize()) {
                    val w = 6.dp.toPx()
                    val inset = Offset(w / 2, w / 2)
                    val sz = Size(size.width - w, size.height - w)
                    drawArc(Color.White.copy(alpha = 0.12f), -90f, 360f, false, inset, sz, style = Stroke(w))
                    drawArc(Palette.mint, -90f, 360f * progress, false, inset, sz, style = Stroke(w, cap = StrokeCap.Round))
                }
                Text("$doneToday/$total", color = Palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.width(16.dp))
            Column {
                Text(
                    if (leftToday == 0) "All done for today" else "$leftToday left today",
                    color = Palette.text, fontSize = 18.sp, fontWeight = FontWeight.Bold,
                )
                Text(
                    when {
                        leftToday == 0 && total > 0 -> "Nice work. Enjoy the quiet."
                        leftToday == 0 -> "Nothing planned. Add something below."
                        pinned -> "Pinned to your lock screen"
                        else -> "Tap a circle when it's done"
                    },
                    color = Palette.sub, fontSize = 13.sp,
                )
            }
        }
    }
}

@Composable
private fun SectionHeader(label: String, late: Boolean) {
    Text(
        label.uppercase(),
        color = if (late) Palette.warn else Palette.sub,
        fontSize = 12.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(start = 4.dp, top = 18.dp, bottom = 8.dp),
    )
}

@Composable
private fun TimelineRow(
    t: Task, now: Long, first: Boolean, last: Boolean,
    onDone: () -> Unit, onEdit: () -> Unit, onDelete: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var checked by remember(t.id, t.dueAt) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val haptic = LocalHapticFeedback.current
    val fill by animateColorAsState(if (checked) Palette.mint else Color.Transparent, label = "fill")
    val late = t.dueAt < now
    val tone = if (late) Palette.warn else Palette.accent
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
        Text(
            Fmt.time(t.dueAt),
            color = if (late) Palette.warn else Palette.sub,
            fontSize = 12.sp, fontWeight = FontWeight.Medium,
            modifier = Modifier.width(64.dp).padding(top = 17.dp, start = 4.dp),
        )
        Canvas(Modifier.width(22.dp).fillMaxHeight()) {
            val cx = size.width / 2
            val dotY = 22.dp.toPx()
            drawLine(
                color = Palette.cardHi,
                start = Offset(cx, if (first) dotY else 0f),
                end = Offset(cx, if (last) dotY else size.height),
                strokeWidth = 2.dp.toPx(),
            )
            drawCircle(tone, radius = 6.dp.toPx(), center = Offset(cx, dotY))
        }
        Row(
            Modifier.weight(1f).padding(start = 6.dp, bottom = 10.dp)
                .clip(RoundedCornerShape(18.dp)).background(Palette.card)
                .border(1.dp, Color.White.copy(alpha = 0.06f), RoundedCornerShape(18.dp))
                .clickable(onClick = onEdit).padding(start = 12.dp, top = 10.dp, bottom = 10.dp, end = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                Modifier.size(48.dp).clip(CircleShape)
                    .clickable(role = Role.Checkbox, onClickLabel = "Mark ${t.title} done") {
                        if (!checked) {
                            checked = true
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            scope.launch { delay(380); onDone() }
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    Modifier.size(26.dp).clip(CircleShape).background(fill)
                        .border(2.dp, if (checked) Palette.mint else tone, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    if (checked) Icon(Icons.Default.Check, null, tint = Palette.bg, modifier = Modifier.size(15.dp))
                }
            }
            Spacer(Modifier.width(4.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    t.title, color = if (checked) Palette.sub else Palette.text, fontSize = 15.sp, fontWeight = FontWeight.Medium,
                    textDecoration = if (checked) TextDecoration.LineThrough else null,
                )
                val sub = listOfNotNull(
                    if (late) Fmt.late(t.dueAt, now) else null,
                    if (t.repeatDaily) "Repeats daily" else null,
                ).joinToString(" · ")
                if (sub.isNotEmpty()) Text(sub, color = if (late) Palette.warn else Palette.sub, fontSize = 12.sp)
            }
            IconButton(onClick = onDelete) {
                Icon(Icons.Default.Close, "Delete ${t.title}", tint = Palette.sub, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
private fun Pill(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        label,
        color = if (selected) Color.White else Palette.sub,
        fontSize = 13.sp, fontWeight = FontWeight.Medium,
        modifier = Modifier.clip(RoundedCornerShape(50))
            .background(if (selected) Palette.accent else Palette.cardHi)
            .clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 8.dp),
    )
}

@Composable
private fun Composer(
    text: String, onText: (String) -> Unit,
    due: Long, now: Long, preset: String, repeat: Boolean, editing: Boolean,
    focusRequester: FocusRequester,
    onPreset: (String, Long) -> Unit, onPick: () -> Unit, onRepeat: () -> Unit,
    onSubmit: () -> Unit, onCancelEdit: () -> Unit,
) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp))
            .background(Palette.card).border(1.dp, Color.White.copy(alpha = 0.06f), RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)).navigationBarsPadding().imePadding()
            .padding(horizontal = 16.dp, vertical = 14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (text.isEmpty()) {
                    Text(if (editing) "Edit task" else "What do you need to do?", color = Palette.sub, fontSize = 17.sp)
                }
                BasicTextField(
                    value = text, onValueChange = onText, singleLine = true,
                    textStyle = TextStyle(color = Palette.text, fontSize = 17.sp),
                    cursorBrush = SolidColor(Palette.accent),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { onSubmit() }),
                    modifier = Modifier.fillMaxWidth().focusRequester(focusRequester),
                )
            }
            if (editing) {
                IconButton(onClick = onCancelEdit) { Icon(Icons.Default.Close, "Cancel edit", tint = Palette.sub) }
            }
            Box(
                Modifier.size(46.dp).clip(CircleShape).background(Brush.linearGradient(listOf(Palette.accent, Palette.accent2))).clickable(onClick = onSubmit),
                contentAlignment = Alignment.Center,
            ) { Icon(if (editing) Icons.Default.Check else Icons.Default.Add, "Save", tint = Color.White) }
        }
        Spacer(Modifier.height(12.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Pill("+1 hr", preset == "1h") { onPreset("1h", roundUp5(System.currentTimeMillis() + 3_600_000L)) }
            Pill("+3 hr", preset == "3h") { onPreset("3h", roundUp5(System.currentTimeMillis() + 3 * 3_600_000L)) }
            if (todayAt(20) > now) Pill("Tonight", preset == "tonight") { onPreset("tonight", todayAt(20)) }
            Pill("Tmrw 9am", preset == "tmrw") { onPreset("tmrw", tomorrowAt(9)) }
            Pill("Pick…", preset == "custom", onPick)
        }
        Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Default.Notifications, null, tint = Palette.accent, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(6.dp))
            Text(
                Fmt.day(due, now) + ", " + Fmt.time(due),
                color = Palette.text, fontSize = 13.sp, modifier = Modifier.weight(1f),
            )
            Pill("Repeat daily", repeat, onRepeat)
        }
    }
}
