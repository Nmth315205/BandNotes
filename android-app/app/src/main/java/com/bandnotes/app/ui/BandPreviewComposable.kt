package com.bandnotes.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.bandnotes.app.model.BandBlock
import com.bandnotes.app.model.BandFontSize
import com.bandnotes.app.model.NoteItem
import com.bandnotes.app.service.BandSyncEngine
import com.bandnotes.app.service.TextProcessor
import java.util.Base64

private val CyanAccent = Color(0xFF38BDF8)
private val AmberAccent = Color(0xFFF5C451)
private val MintAccent = Color(0xFF86EFAC)

@Composable
fun BandPreviewComposable(note: NoteItem) {
    var fontSize by remember { mutableStateOf(BandFontSize.MEDIUM) }
    val prepared = remember(note) { TextProcessor.prepareForBand(note) }
    val b64Len = remember(prepared.bodyJsonBytes) {
        Base64.getEncoder().encodeToString(prepared.bodyJsonBytes).length
    }
    val estChunks = maxOf(1, (b64Len + BandSyncEngine.CHUNK_BASE64_LENGTH - 1) / BandSyncEngine.CHUNK_BASE64_LENGTH)
    val estSec = estChunks * 0.065 + 0.25

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            BandFontSize.entries.forEach { size ->
                FilterChip(
                    selected = fontSize == size,
                    onClick = { fontSize = size },
                    label = { Text("Cỡ ${size.code}") }
                )
            }
        }

        Spacer(modifier = Modifier.height(10.dp))

        // Xiaomi Band 212 x 520 Pill Bezel
        Box(
            modifier = Modifier
                .width(228.dp)
                .height(536.dp)
                .clip(RoundedCornerShape(106.dp))
                .background(Color(0xFF242428))
                .padding(8.dp)
        ) {
            Column(
                modifier = Modifier
                    .width(212.dp)
                    .height(520.dp)
                    .clip(RoundedCornerShape(98.dp))
                    .background(Color.Black)
                    .padding(top = 30.dp, bottom = 24.dp, start = 10.dp, end = 10.dp)
            ) {
                // Header
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier
                            .size(26.dp)
                            .clip(CircleShape)
                            .background(Color(0xFF1C1C20)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("‹", color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                    }
                    Spacer(modifier = Modifier.width(6.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (prepared.pin == 1) {
                                Text("★ ", color = AmberAccent, fontSize = 13.sp)
                            }
                            Text(
                                text = prepared.title,
                                color = Color.White,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        if (prepared.tag.isNotEmpty()) {
                            Text(
                                text = "#${prepared.tag}",
                                color = CyanAccent,
                                fontSize = 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }

                HorizontalDivider(color = Color(0xFF27272A))

                // Body blocks
                if (prepared.blocks.isEmpty()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("Văn bản trống", color = Color.Gray, fontSize = 14.sp)
                    }
                } else {
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .verticalScroll(rememberScrollState())
                            .padding(top = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        prepared.blocks.forEach { block ->
                            BandBlockPreviewRow(block = block, fontSize = fontSize)
                        }
                        Text(
                            text = "— Hết —",
                            color = Color(0xFF62626B),
                            fontSize = 12.sp,
                            textAlign = TextAlign.Center,
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 8.dp)
                        )
                    }
                }

                // Bottom bar
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 6.dp),
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Box(
                        modifier = Modifier
                            .width(90.dp)
                            .height(30.dp)
                            .clip(RoundedCornerShape(15.dp))
                            .background(Color(0xFF18181B)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("Cỡ ${fontSize.code}", color = Color.White, fontSize = 12.sp)
                    }
                    Box(
                        modifier = Modifier
                            .width(90.dp)
                            .height(30.dp)
                            .clip(RoundedCornerShape(15.dp))
                            .background(Color(0xFF18181B)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("☀ Tự tắt", color = Color.Gray, fontSize = 12.sp)
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(10.dp))
        Text(
            text = "${prepared.blocks.size} khối  •  ${prepared.bodyJsonBytes.size} B  •  ~${String.format("%.1f", estSec)}s BLE",
            color = Color(0xFF9CA3AF),
            fontSize = 12.sp
        )
    }
}

@Composable
private fun BandBlockPreviewRow(block: BandBlock, fontSize: BandFontSize) {
    val base = fontSize.sp
    when (block.kind) {
        BandBlock.Kind.H1 -> {
            Column(modifier = Modifier.fillMaxWidth()) {
                Text(
                    text = block.text,
                    color = CyanAccent,
                    fontSize = (base + 2).sp,
                    fontWeight = FontWeight.Bold,
                    lineHeight = (base + 7).sp
                )
                Spacer(modifier = Modifier.height(3.dp))
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(1.dp)
                        .background(CyanAccent.copy(alpha = 0.35f))
                )
            }
        }
        BandBlock.Kind.H2 -> {
            Text(
                text = block.text,
                color = AmberAccent,
                fontSize = (base + 1).sp,
                fontWeight = FontWeight.Bold,
                lineHeight = (base + 6).sp
            )
        }
        BandBlock.Kind.H3, BandBlock.Kind.BOLD -> {
            Text(
                text = block.text,
                color = Color.White,
                fontSize = base.sp,
                fontWeight = FontWeight.Bold,
                lineHeight = (base + 5).sp
            )
        }
        BandBlock.Kind.P -> {
            Column(modifier = Modifier.fillMaxWidth()) {
                if (block.label.isNotEmpty()) {
                    Text(
                        text = block.label,
                        color = CyanAccent,
                        fontSize = base.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
                Text(
                    text = block.text,
                    color = Color(0xFFE4E4E7),
                    fontSize = base.sp,
                    lineHeight = (base + 6).sp
                )
            }
        }
        BandBlock.Kind.LI -> {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = if (block.indent > 0) 10.dp else 0.dp)
            ) {
                Text(
                    text = (block.marker.ifEmpty { "•" }) + " ",
                    color = if (block.indent > 0) AmberAccent else CyanAccent,
                    fontSize = maxOf(13, base - 2).sp,
                    fontWeight = FontWeight.Bold
                )
                Column(modifier = Modifier.weight(1f)) {
                    if (block.label.isNotEmpty()) {
                        Text(
                            text = block.label,
                            color = Color.White,
                            fontSize = maxOf(13, base - 1).sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                    Text(
                        text = block.text,
                        color = Color(0xFFE4E4E7),
                        fontSize = maxOf(13, base - 1).sp,
                        lineHeight = (base + 4).sp
                    )
                }
            }
        }
        BandBlock.Kind.TODO -> {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = if (block.indent > 0) 10.dp else 0.dp)
            ) {
                Text(
                    text = if (block.checked) "✓ " else "○ ",
                    color = if (block.checked) Color(0xFF22C55E) else Color.Gray,
                    fontSize = maxOf(14, base - 1).sp,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    text = block.text,
                    color = if (block.checked) Color(0xFF8B8B94) else Color(0xFFF4F4F5),
                    fontSize = maxOf(13, base - 1).sp,
                    lineHeight = (base + 4).sp
                )
            }
        }
        BandBlock.Kind.QUOTE -> {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(8.dp))
                    .background(Color(0xFF111924))
            ) {
                Box(
                    modifier = Modifier
                        .width(3.dp)
                        .height(36.dp)
                        .background(CyanAccent)
                )
                Column(modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp)) {
                    if (block.label.isNotEmpty()) {
                        Text(
                            text = block.label,
                            color = CyanAccent,
                            fontSize = maxOf(13, base - 2).sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                    Text(
                        text = block.text,
                        color = Color(0xFFCBD5E1),
                        fontSize = maxOf(13, base - 2).sp,
                        lineHeight = (base + 3).sp
                    )
                }
            }
        }
        BandBlock.Kind.CODE -> {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(8.dp))
                    .background(Color(0xFF18181C))
                    .padding(8.dp)
            ) {
                Text(
                    text = block.text,
                    color = MintAccent,
                    fontSize = maxOf(12, base - 4).sp,
                    fontFamily = FontFamily.Monospace,
                    lineHeight = (base + 1).sp
                )
            }
        }
        BandBlock.Kind.TABLE -> {
            Column(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .clip(RoundedCornerShape(6.dp))
                        .border(1.dp, Color(0xFF27272A), RoundedCornerShape(6.dp))
                ) {
                    Row(modifier = Modifier.background(Color(0xFF122130))) {
                        block.headers.forEachIndexed { ci, cell ->
                            val w = block.colWidths.getOrElse(ci) { 68 }.dp
                            Text(
                                text = cell,
                                color = CyanAccent,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier
                                    .width(w)
                                    .border(0.5.dp, Color(0xFF27272A))
                                    .padding(4.dp)
                            )
                        }
                    }
                    block.rows.forEachIndexed { ri, row ->
                        Row(modifier = Modifier.background(if (ri % 2 == 1) Color(0xFF141418) else Color(0xFF0A0A0C))) {
                            row.forEachIndexed { ci, cell ->
                                val w = block.colWidths.getOrElse(ci) { 68 }.dp
                                Text(
                                    text = cell,
                                    color = Color(0xFFE4E4E7),
                                    fontSize = 11.sp,
                                    modifier = Modifier
                                        .width(w)
                                        .border(0.5.dp, Color(0xFF27272A))
                                        .padding(4.dp)
                                )
                            }
                        }
                    }
                }
                if (block.totalTableWidth > 188) {
                    Text(
                        text = "← Vuốt ngang xem bảng →",
                        color = Color.Gray,
                        fontSize = 10.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 2.dp)
                    )
                }
            }
        }
        BandBlock.Kind.HR -> {
            HorizontalDivider(
                color = Color(0xFF32323B),
                modifier = Modifier.padding(vertical = 4.dp)
            )
        }
    }
}
