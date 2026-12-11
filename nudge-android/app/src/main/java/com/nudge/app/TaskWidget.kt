package com.nudge.app

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.updateAll
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider

val TaskIdKey = ActionParameters.Key<Long>("task_id")

class TaskWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val open = TaskStore.all(context).filter { !it.done }.sortedBy { it.dueAt }
        provideContent { WidgetContent(context, open) }
    }
}

class TaskWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TaskWidget()
}

class CompleteAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val id = parameters[TaskIdKey] ?: return
        TaskActions.complete(context, id)
        Notifier.updatePinned(context)
        TaskWidget().updateAll(context)
    }
}

@Composable
private fun WidgetContent(context: Context, open: List<Task>) {
    val now = System.currentTimeMillis()
    Column(
        GlanceModifier.fillMaxSize()
            .background(ColorProvider(Palette.bg))
            .cornerRadius(24.dp)
            .padding(14.dp)
    ) {
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(
                GlanceModifier.defaultWeight()
                    .clickable(actionStartActivity(Intent(context, MainActivity::class.java)))
            ) {
                Text(
                    "Up next",
                    style = TextStyle(
                        color = ColorProvider(Palette.text),
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
                Text(
                    if (open.isEmpty()) "Nothing pending" else "${open.size} open",
                    style = TextStyle(color = ColorProvider(Palette.sub), fontSize = 12.sp),
                )
            }
            Box(
                GlanceModifier.size(34.dp)
                    .background(ColorProvider(Palette.accent))
                    .cornerRadius(17.dp)
                    .clickable(
                        actionStartActivity(
                            Intent(context, MainActivity::class.java).putExtra("focus_add", true)
                        )
                    ),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    "+",
                    style = TextStyle(
                        color = ColorProvider(androidx.compose.ui.graphics.Color.White),
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
        }
        Spacer(GlanceModifier.height(8.dp))
        if (open.isEmpty()) {
            Text(
                "All clear. Tap + to add something.",
                style = TextStyle(color = ColorProvider(Palette.mint), fontSize = 13.sp),
            )
        } else {
            LazyColumn {
                items(open.take(10), itemId = { it.id }) { t -> WidgetRow(t, now) }
            }
        }
    }
}

@Composable
private fun WidgetRow(t: Task, now: Long) {
    val late = t.dueAt < now
    val tone = if (late) Palette.warn else Palette.accent
    Row(GlanceModifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(
            GlanceModifier.size(44.dp)
                .clickable(actionRunCallback<CompleteAction>(actionParametersOf(TaskIdKey to t.id))),
            contentAlignment = Alignment.Center,
        ) {
            Image(
                provider = ImageProvider(R.drawable.ic_circle),
                contentDescription = "Mark ${t.title} done",
                colorFilter = ColorFilter.tint(ColorProvider(tone)),
                modifier = GlanceModifier.size(26.dp),
            )
        }
        Spacer(GlanceModifier.width(4.dp))
        Column(GlanceModifier.defaultWeight()) {
            Text(
                t.title,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(Palette.text),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
            Text(
                if (late) Fmt.late(t.dueAt, now) else Fmt.short(t.dueAt, now),
                style = TextStyle(color = ColorProvider(if (late) Palette.warn else Palette.sub), fontSize = 12.sp),
            )
        }
    }
}
