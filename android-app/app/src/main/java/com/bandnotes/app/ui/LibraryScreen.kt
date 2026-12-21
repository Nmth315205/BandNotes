package com.bandnotes.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.FileOpen
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material.icons.filled.Watch
import androidx.compose.material.icons.outlined.StarBorder
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.bandnotes.app.model.BandRenderMode
import com.bandnotes.app.model.NoteItem
import com.bandnotes.app.service.SyncUiState
import com.bandnotes.app.service.TextProcessor

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LibraryScreen(
    notes: List<NoteItem>,
    allTags: List<String>,
    syncState: SyncUiState,
    isBandReady: Boolean,
    onCreateNew: () -> Unit,
    onEditNote: (NoteItem) -> Unit,
    onTogglePin: (String) -> Unit,
    onToggleSync: (String) -> Unit,
    onDeleteNote: (String) -> Unit,
    onImportFile: () -> Unit,
    onTriggerSync: () -> Unit
) {
    var searchText by remember { mutableStateOf("") }
    var selectedFilter by remember { mutableStateOf("__ALL__") }

    val filtered = remember(notes, searchText, selectedFilter) {
        notes.filter { note ->
            val matchesFilter = when (selectedFilter) {
                "__ALL__" -> true
                "__PIN__" -> note.isPinned
                "__SYNC__" -> note.syncToBand
                else -> note.tag.trim() == selectedFilter
            }
            if (!matchesFilter) return@filter false
            if (searchText.isBlank()) return@filter true
            note.title.contains(searchText, ignoreCase = true) ||
                note.rawContent.contains(searchText, ignoreCase = true) ||
                note.tag.contains(searchText, ignoreCase = true)
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("BandNotes", fontWeight = FontWeight.Bold) },
                actions = {
                    IconButton(onClick = onImportFile) {
                        Icon(Icons.Default.FileOpen, contentDescription = "Nhập .md/.txt")
                    }
                    if (isBandReady) {
                        IconButton(onClick = onTriggerSync, enabled = !syncState.isSyncing) {
                            Icon(Icons.Default.Sync, contentDescription = "Đồng bộ ngay")
                        }
                    }
                }
            )
        },
        floatingActionButton = {
            FloatingActionButton(onClick = onCreateNew) {
                Icon(Icons.Default.Add, contentDescription = "Tạo ghi chú")
            }
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 14.dp)
        ) {
            OutlinedTextField(
                value = searchText,
                onValueChange = { searchText = it },
                placeholder = { Text("Tìm tiêu đề, thẻ, nội dung...") },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth()
            )

            Spacer(modifier = Modifier.height(8.dp))

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                FilterChip(
                    selected = selectedFilter == "__ALL__",
                    onClick = { selectedFilter = "__ALL__" },
                    label = { Text("Tất cả (${notes.size})") }
                )
                FilterChip(
                    selected = selectedFilter == "__PIN__",
                    onClick = { selectedFilter = "__PIN__" },
                    label = { Text("★ Ghim") }
                )
                FilterChip(
                    selected = selectedFilter == "__SYNC__",
                    onClick = { selectedFilter = "__SYNC__" },
                    label = { Text("Bật đồng bộ (${notes.count { it.syncToBand }})") }
                )
                allTags.forEach { tag ->
                    FilterChip(
                        selected = selectedFilter == tag,
                        onClick = { selectedFilter = tag },
                        label = { Text("#$tag") }
                    )
                }
            }

            if (syncState.isSyncing) {
                Spacer(modifier = Modifier.height(6.dp))
                LinearProgressIndicator(
                    progress = { syncState.progress },
                    modifier = Modifier.fillMaxWidth()
                )
                Text(
                    text = syncState.statusText,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }

            Spacer(modifier = Modifier.height(8.dp))

            if (filtered.isEmpty()) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text(
                        text = "Chưa có văn bản phù hợp.\nBấm nút + để tạo mới hoặc biểu tượng tệp để nhập .md / .txt.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
            } else {
                LazyColumn(
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(bottom = 84.dp)
                ) {
                    items(filtered, key = { it.id }) { note ->
                        NoteCardRow(
                            note = note,
                            onClick = { onEditNote(note) },
                            onTogglePin = { onTogglePin(note.id) },
                            onToggleSync = { onToggleSync(note.id) },
                            onDelete = { onDeleteNote(note.id) }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NoteCardRow(
    note: NoteItem,
    onClick: () -> Unit,
    onTogglePin: () -> Unit,
    onToggleSync: () -> Unit,
    onDelete: () -> Unit
) {
    val preview = remember(note.rawContent, note.renderMode) {
        val txt = if (note.renderMode == BandRenderMode.RAW_PLAIN) note.rawContent
        else TextProcessor.cleanMarkdown(note.rawContent)
        txt.replace("\n", " ")
    }

    Card(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f))
    ) {
        Column(modifier = Modifier.padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (note.isPinned) {
                    Icon(
                        Icons.Default.Star,
                        contentDescription = null,
                        tint = Color(0xFFF5C451),
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(4.dp))
                }
                Text(
                    text = note.title.ifBlank { "Không tiêu đề" },
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                IconButton(onClick = onTogglePin, modifier = Modifier.size(30.dp)) {
                    Icon(
                        imageVector = if (note.isPinned) Icons.Default.Star else Icons.Outlined.StarBorder,
                        contentDescription = "Ghim",
                        tint = if (note.isPinned) Color(0xFFF5C451) else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(18.dp)
                    )
                }
                IconButton(onClick = onToggleSync, modifier = Modifier.size(30.dp)) {
                    Icon(
                        imageVector = Icons.Default.Watch,
                        contentDescription = "Đồng bộ lên Band",
                        tint = if (note.syncToBand) Color(0xFF38BDF8) else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f),
                        modifier = Modifier.size(18.dp)
                    )
                }
                IconButton(onClick = onDelete, modifier = Modifier.size(30.dp)) {
                    Icon(
                        imageVector = Icons.Default.Delete,
                        contentDescription = "Xóa",
                        tint = MaterialTheme.colorScheme.error.copy(alpha = 0.8f),
                        modifier = Modifier.size(18.dp)
                    )
                }
            }

            if (preview.isNotBlank()) {
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = preview,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Spacer(modifier = Modifier.height(8.dp))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (note.tag.isNotBlank()) {
                    Text(
                        text = "#${note.tag}",
                        color = Color(0xFF38BDF8),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = if (note.renderMode == BandRenderMode.MARKDOWN) {
                        Color(0xFF38BDF8).copy(alpha = 0.16f)
                    } else {
                        MaterialTheme.colorScheme.surfaceVariant
                    }
                ) {
                    Text(
                        text = note.renderMode.shortBadge,
                        fontSize = 11.sp,
                        color = if (note.renderMode == BandRenderMode.MARKDOWN) Color(0xFF38BDF8) else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                    )
                }
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = "${preview.length} ký tự",
                    fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}
