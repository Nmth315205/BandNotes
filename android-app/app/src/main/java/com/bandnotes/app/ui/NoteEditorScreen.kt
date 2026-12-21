package com.bandnotes.app.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bandnotes.app.model.BandRenderMode
import com.bandnotes.app.model.NoteItem

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NoteEditorScreen(
    initialNote: NoteItem,
    isExisting: Boolean,
    existingTags: List<String>,
    onSave: (NoteItem) -> Unit,
    onDelete: (() -> Unit)?,
    onBack: () -> Unit
) {
    var draft by remember(initialNote.id) { mutableStateOf(initialNote) }
    var activeTab by remember { mutableIntStateOf(0) } // 0 = Edit, 1 = Preview
    val clipboard = LocalClipboardManager.current

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(draft.title.ifBlank { "Ghi chú mới" }, maxLines = 1) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Quay lại")
                    }
                },
                actions = {
                    if (isExisting && onDelete != null) {
                        IconButton(onClick = onDelete) {
                            Icon(Icons.Default.Delete, contentDescription = "Xóa")
                        }
                    }
                    TextButton(onClick = { onSave(draft) }) {
                        Text("Lưu", fontWeight = FontWeight.Bold)
                    }
                }
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 14.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                FilterChip(
                    selected = activeTab == 0,
                    onClick = { activeTab = 0 },
                    label = { Text("Soạn thảo") },
                    modifier = Modifier.weight(1f)
                )
                FilterChip(
                    selected = activeTab == 1,
                    onClick = { activeTab = 1 },
                    label = { Text("Xem trước 212×520") },
                    modifier = Modifier.weight(1f)
                )
            }

            Spacer(modifier = Modifier.height(8.dp))

            if (activeTab == 1) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .verticalScroll(rememberScrollState())
                ) {
                    BandPreviewComposable(note = draft)
                }
            } else {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedTextField(
                        value = draft.title,
                        onValueChange = { draft = draft.copy(title = it) },
                        label = { Text("Tiêu đề văn bản") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )

                    OutlinedTextField(
                        value = draft.tag,
                        onValueChange = { draft = draft.copy(tag = it) },
                        label = { Text("Thư mục / Thẻ (VD: Học tập, Công việc)") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )

                    if (existingTags.isNotEmpty()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            existingTags.forEach { t ->
                                FilterChip(
                                    selected = draft.tag == t,
                                    onClick = { draft = draft.copy(tag = t) },
                                    label = { Text("#$t") }
                                )
                            }
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("Ghim lên đầu (★)")
                        Switch(
                            checked = draft.isPinned,
                            onCheckedChange = { draft = draft.copy(isPinned = it) }
                        )
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("Đồng bộ lên Band")
                        Switch(
                            checked = draft.syncToBand,
                            onCheckedChange = { draft = draft.copy(syncToBand = it) }
                        )
                    }

                    Text("Định dạng trên Band", style = MaterialTheme.typography.labelLarge)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        BandRenderMode.entries.forEach { mode ->
                            FilterChip(
                                selected = draft.renderMode == mode,
                                onClick = {
                                    draft = draft.copy(
                                        renderMode = mode,
                                        stripMarkdown = mode != BandRenderMode.RAW_PLAIN
                                    )
                                },
                                label = { Text(mode.displayName) }
                            )
                        }
                    }
                    Text(
                        text = draft.renderMode.descriptionText,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("Nội dung (Markdown / văn bản thuần)", style = MaterialTheme.typography.labelLarge)
                        OutlinedButton(onClick = {
                            val clip = clipboard.getText()?.text
                            if (!clip.isNullOrEmpty()) {
                                val next = if (draft.rawContent.isEmpty()) clip else "${draft.rawContent}\n$clip"
                                draft = draft.copy(rawContent = next)
                            }
                        }) {
                            Icon(Icons.Default.ContentPaste, contentDescription = null)
                            Text(" Dán")
                        }
                    }

                    OutlinedTextField(
                        value = draft.rawContent,
                        onValueChange = { draft = draft.copy(rawContent = it) },
                        placeholder = { Text("Nhập nội dung Markdown, danh sách, bảng, công thức...") },
                        minLines = 10,
                        modifier = Modifier.fillMaxWidth()
                    )

                    Button(
                        onClick = { onSave(draft) },
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 8.dp)
                    ) {
                        Text("Lưu ghi chú")
                    }
                }
            }
        }
    }
}
