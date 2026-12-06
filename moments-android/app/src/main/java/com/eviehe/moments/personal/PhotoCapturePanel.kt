package com.eviehe.moments.personal

import android.graphics.Bitmap
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/** Initial photo/segmentation checkpoint. Explicit Add sticker is diagnostic;
 * the final product requires root-owned continuous lift/drop, still open. */
@Composable
fun PhotoCapturePanel(page:String,onClose:()->Unit,onSaved:()->Unit){
    val context=LocalContext.current.applicationContext
    val sourceStore=remember{PhotoSource(context)}
    val segmenter=remember{SubjectSegmenter(context)}
    val dao=remember{JournalDatabase.open(context).journal()}
    val scope=rememberCoroutineScope()
    var photo by remember{mutableStateOf<SourcePhoto?>(null)}
    var cutout by remember{mutableStateOf<Bitmap?>(null)}
    var busy by remember{mutableStateOf(false)}
    var error by remember{mutableStateOf<String?>(null)}
    var transaction by remember{mutableStateOf(UUID.randomUUID().toString())}
    val picker=rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()){uri->
        if(uri==null){onClose();return@rememberLauncherForActivityResult}
        busy=true
        scope.launch{
            try{photo=sourceStore.import(uri)}
            catch(e:CancellationException){throw e}
            catch(e:Exception){error="Could not open this photo."}
            finally{busy=false}
        }
    }
    LaunchedEffect(Unit){picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))}
    BackHandler{if(!busy)onClose()}
    fun save(sticker:Boolean){
        val src=photo?:return
        val bitmap=cutout
        if(busy || sticker && bitmap==null)return
        busy=true;error=null
        scope.launch{
            try{
                val key=if(sticker)sourceStore.storeCutout(requireNotNull(bitmap))else src.key
                dao.saveMedia(MediaPlacement(transaction,page,key,src.key,if(sticker)"sticker" else "photo"))
                onSaved()
            }catch(e:CancellationException){throw e}
            catch(e:Exception){error="Could not save. Try again."}
            finally{busy=false}
        }
    }
    Column(Modifier.fillMaxSize(),horizontalAlignment=Alignment.CenterHorizontally){
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween){
            TextButton(onClick=onClose,enabled=!busy){Text("Back")}
            Text("Photo",Modifier.align(Alignment.CenterVertically))
            Spacer(Modifier.width(56.dp))
        }
        val src=photo
        if(src!=null){
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth(),contentAlignment=Alignment.Center){
                val ratio=src.preview.width.toFloat()/src.preview.height
                val w=minOf(maxWidth,maxHeight*ratio)
                val h=w/ratio
                Image(src.preview.asImageBitmap(),"Original photo",Modifier.size(w,h)
                    .pointerInput(src,busy){if(!busy)detectTapGestures(onLongPress={point->
                        busy=true;error=null;cutout=null;transaction=UUID.randomUUID().toString()
                        scope.launch{
                            try{
                                cutout=segmenter.lift(src.preview,(point.x/size.width).coerceIn(0f,1f),(point.y/size.height).coerceIn(0f,1f))
                                if(cutout==null)error="No subject found. Try another spot."
                            }catch(e:CancellationException){throw e}
                            catch(e:Exception){error="Could not isolate this subject."}
                            finally{busy=false}
                        }
                    })},contentScale=ContentScale.Fit)
            }
            cutout?.let{Image(it.asImageBitmap(),"Isolated subject",Modifier.size(112.dp).padding(6.dp),contentScale=ContentScale.Fit)}
            if(busy)CircularProgressIndicator(Modifier.size(24.dp))
            error?.let{Text(it,color=MaterialTheme.colorScheme.error)}
            Row{
                TextButton(onClick={save(false)},enabled=!busy){Text("Keep photo")}
                TextButton(onClick={save(true)},enabled=!busy&&cutout!=null){Text("Add sticker")}
            }
        }else if(busy)CircularProgressIndicator()else error?.let{Text(it)}
    }
}

@Composable
fun PageMedia(page:String){
    val context=LocalContext.current.applicationContext
    val dao=remember{JournalDatabase.open(context).journal()}
    val store=remember{PhotoSource(context)}
    val values by remember(page){dao.placements(page)}.collectAsState(initial=emptyList())
    // Diagnostic strip, not the freeform paper renderer.
    Column(Modifier.fillMaxWidth()){
        values.forEach{item->
            var image by remember(item.mediaKey){mutableStateOf<Bitmap?>(null)}
            LaunchedEffect(item.mediaKey){image=runCatching{store.readPreview(item.mediaKey)}.getOrNull()}
            image?.let{Image(it.asImageBitmap(),item.kind,Modifier.fillMaxWidth().height(120.dp).padding(8.dp),contentScale=ContentScale.Fit)}
        }
    }
}
