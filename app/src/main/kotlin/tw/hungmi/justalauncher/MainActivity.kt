package tw.hungmi.justalauncher

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.KeyEvent
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.FrameLayout
import android.widget.GridView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast

private const val ACTION_VIEW_INPUTS = "com.android.tv.action.VIEW_INPUTS"
private const val KEY_ORDER = "order"
private const val KEY_HIDDEN = "hidden"
private const val KEY_INPUTS = "inputs"

class Tile(
    val key: String,
    val label: String,
    val image: Drawable?,
    val isBanner: Boolean,
    val intent: Intent,
    val packageName: String? = null,
)

private enum class MenuAction { MOVE, INFO, HIDE, SHOW_HIDDEN }

class MainActivity : Activity() {

    private lateinit var grid: GridView
    private lateinit var hiddenBadge: ImageView
    private lateinit var menu: LinearLayout
    private lateinit var actionViews: Map<MenuAction, ImageView>
    private val adapter = TileAdapter()

    private var allTiles: List<Tile> = emptyList()
    private val hiddenKeys = mutableSetOf<String>()
    private var showingHidden = false

    // 長按 OK 彈出純圖示選單；menuPos 是目前操作的那格，-1 = 沒開選單
    private var menuPos = -1
    private var menuActions: List<MenuAction> = emptyList()
    private var menuIndex = 0

    // 選「移動」進入移動模式，moving 是正在移的那格；-1 = 沒在移
    private var moving = -1
    private var confirmDown = false
    private var backDown = false

    private val packageReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = load()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.main)
        grid = findViewById(R.id.grid)
        hiddenBadge = findViewById(R.id.hidden_badge)
        menu = findViewById(R.id.menu)
        actionViews = mapOf(
            MenuAction.MOVE to findViewById(R.id.action_move),
            MenuAction.INFO to findViewById(R.id.action_info),
            MenuAction.HIDE to findViewById(R.id.action_hide),
            MenuAction.SHOW_HIDDEN to findViewById(R.id.action_show_hidden),
        )
        actionViews.forEach { (action, view) ->
            view.setOnClickListener {
                val i = menuActions.indexOf(action)
                if (menuPos >= 0 && i >= 0) {
                    menuIndex = i
                    executeMenuAction()
                }
            }
        }
        grid.adapter = adapter
        grid.setOnItemClickListener { _, _, position, _ ->
            val tile = adapter.items[position]
            if (showingHidden) unhide(tile, position) else launch(tile)
        }
        grid.setOnItemLongClickListener { _, _, position, _ ->
            if (!showingHidden) openMenu(position)
            true
        }
        load()
    }

    override fun onStart() {
        super.onStart()
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_CHANGED)
            addDataScheme("package")
        }
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(packageReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(packageReceiver, filter)
        }
    }

    override fun onStop() {
        closeMenu()
        endMove()
        if (showingHidden) {
            showingHidden = false
            refresh()
        }
        unregisterReceiver(packageReceiver)
        super.onStop()
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        closeMenu()
        endMove()
        if (showingHidden) {
            showingHidden = false
            refresh()
        }
        grid.setSelection(0) // 再按一次 HOME 回到第一格
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Home 不能被 BACK 關掉
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val down = event.action == KeyEvent.ACTION_DOWN
        if (menuPos >= 0) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_DPAD_LEFT -> if (down && menuIndex > 0) selectMenu(menuIndex - 1)
                KeyEvent.KEYCODE_DPAD_RIGHT -> if (down && menuIndex < menuActions.lastIndex) selectMenu(menuIndex + 1)
                KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN -> Unit
                KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER ->
                    // 長按進來時手還按著 OK，那次放開不算；重新按一次才執行
                    if (down && event.repeatCount == 0) confirmDown = true
                    else if (!down && confirmDown) executeMenuAction()
                KeyEvent.KEYCODE_BACK ->
                    if (down && event.repeatCount == 0) backDown = true
                    else if (!down && backDown) closeMenu()
                else -> return super.dispatchKeyEvent(event)
            }
            return true
        }
        if (moving >= 0) {
            val last = adapter.count - 1
            val cols = grid.numColumns.coerceAtLeast(1)
            when (event.keyCode) {
                KeyEvent.KEYCODE_DPAD_LEFT -> if (down && moving > 0) moveTo(moving - 1)
                KeyEvent.KEYCODE_DPAD_RIGHT -> if (down && moving < last) moveTo(moving + 1)
                KeyEvent.KEYCODE_DPAD_UP -> if (down && moving >= cols) moveTo(moving - cols)
                KeyEvent.KEYCODE_DPAD_DOWN -> if (down && moving / cols < last / cols) moveTo(minOf(moving + cols, last))
                KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_BACK ->
                    if (down && event.repeatCount == 0) confirmDown = true
                    else if (!down && confirmDown) endMove()
                else -> return super.dispatchKeyEvent(event)
            }
            return true
        }
        if (showingHidden && event.keyCode == KeyEvent.KEYCODE_BACK) {
            if (down && event.repeatCount == 0) backDown = true
            else if (!down && backDown) {
                backDown = false
                showingHidden = false
                refresh()
                grid.setSelection(0)
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    private fun openMenu(position: Int) {
        val tile = adapter.items[position]
        val actions = buildList {
            add(MenuAction.MOVE)
            if (tile.packageName != null) add(MenuAction.INFO)
            // 至少保留一格在首頁，避免全部隱藏後無法再長按打開選單
            if (adapter.count > 1) add(MenuAction.HIDE)
            if (allTiles.any { it.key in hiddenKeys }) add(MenuAction.SHOW_HIDDEN)
        }
        if (actions.size == 1) {
            startMove(position)
            return
        }
        val child = grid.getChildAt(position - grid.firstVisiblePosition) ?: return
        menuPos = position
        menuActions = actions
        confirmDown = false
        backDown = false
        actionViews.forEach { (action, view) ->
            view.visibility = if (action in actions) View.VISIBLE else View.GONE
        }
        menu.layoutParams = (menu.layoutParams as FrameLayout.LayoutParams).apply {
            width = child.width
            height = child.height
        }
        menu.translationX = child.left.toFloat()
        menu.translationY = child.top.toFloat()
        selectMenu(0)
        menu.visibility = View.VISIBLE
    }

    private fun selectMenu(index: Int) {
        menuIndex = index
        val active = menuActions[index]
        actionViews.forEach { (action, view) ->
            if (action == active) {
                view.setBackgroundResource(R.drawable.focus_frame)
                view.alpha = 1f
            } else {
                view.background = null
                view.alpha = 0.55f
            }
        }
    }

    private fun closeMenu() {
        if (menuPos < 0) return
        menuPos = -1
        confirmDown = false
        backDown = false
        menu.visibility = View.GONE
    }

    private fun executeMenuAction() {
        val pos = menuPos
        val action = menuActions[menuIndex]
        closeMenu()
        when (action) {
            MenuAction.MOVE -> startMove(pos)
            MenuAction.INFO -> openAppInfo(adapter.items[pos])
            MenuAction.HIDE -> hide(adapter.items[pos], pos)
            MenuAction.SHOW_HIDDEN -> {
                showingHidden = true
                backDown = false
                refresh()
                grid.setSelection(0)
            }
        }
    }

    private fun openAppInfo(tile: Tile) {
        val pkg = tile.packageName ?: return
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", pkg, null))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        try {
            startActivity(intent)
        } catch (e: Exception) {
            Toast.makeText(this, "${getString(R.string.launch_failed)} ${tile.label}", Toast.LENGTH_SHORT).show()
        }
    }

    private fun hide(tile: Tile, position: Int) {
        hiddenKeys.add(tile.key)
        saveHidden()
        refresh()
        if (adapter.count > 0) grid.setSelection(minOf(position, adapter.count - 1))
    }

    private fun unhide(tile: Tile, position: Int) {
        hiddenKeys.remove(tile.key)
        saveHidden()
        val hasMoreHidden = allTiles.any { it.key in hiddenKeys }
        if (!hasMoreHidden) showingHidden = false
        refresh()
        if (!showingHidden) {
            val restored = adapter.items.indexOfFirst { it.key == tile.key }
            grid.setSelection(if (restored >= 0) restored else 0)
        } else if (adapter.count > 0) {
            grid.setSelection(minOf(position, adapter.count - 1))
        }
    }

    private fun saveHidden() {
        getPreferences(MODE_PRIVATE).edit()
            .putString(KEY_HIDDEN, hiddenKeys.joinToString("\n"))
            .apply()
    }

    private fun startMove(position: Int) {
        moving = position
        confirmDown = false
        adapter.notifyDataSetChanged() // 那格變半透明
    }

    private fun moveTo(position: Int) {
        adapter.items = adapter.items.toMutableList().apply { add(position, removeAt(moving)) }
        moving = position
        adapter.notifyDataSetChanged()
        grid.setSelection(position)
    }

    private fun endMove() {
        if (moving < 0) return
        moving = -1
        adapter.notifyDataSetChanged()
        allTiles = adapter.items + allTiles.filter { it.key in hiddenKeys }
        getPreferences(MODE_PRIVATE).edit()
            .putString(KEY_ORDER, adapter.items.joinToString("\n") { it.key })
            .apply()
    }

    private fun refresh() {
        val visible = allTiles.filter { it.key !in hiddenKeys }
        val hidden = allTiles.filter { it.key in hiddenKeys }
        if (showingHidden && hidden.isEmpty()) showingHidden = false
        hiddenBadge.visibility = if (showingHidden) View.VISIBLE else View.GONE
        adapter.items = when {
            showingHidden -> hidden
            visible.isNotEmpty() -> visible
            else -> allTiles // 防呆：若所有可見 app 都被移除，避免空白畫面
        }
        adapter.notifyDataSetChanged()
    }

    private fun load() {
        closeMenu()
        endMove() // 移動中裝了或移除 app：先存目前的順序再重排
        val pm = packageManager
        val query = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER)
        val apps = pm.queryIntentActivities(query, 0)
            .filter { it.activityInfo.packageName != packageName }
            .map { ri ->
                val component = ComponentName(ri.activityInfo.packageName, ri.activityInfo.name)
                val banner = ri.activityInfo.loadBanner(pm)
                val launch = Intent(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER)
                    .setComponent(component)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
                Tile(
                    component.flattenToShortString(),
                    ri.loadLabel(pm).toString(),
                    banner ?: ri.loadIcon(pm),
                    banner != null,
                    launch,
                    ri.activityInfo.packageName,
                )
            }
            .sortedBy { it.label.lowercase() }

        // Google TV 內建的輸入端選單（inputplayer）。沒有這個 app 的裝置就不顯示。
        // 用 PNG banner 而不是文字：畫面上只要出現任何文字，字型、排版庫、字元貼圖快取就要 ~8MB
        val inputs = Intent(ACTION_VIEW_INPUTS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val inputsTile = if (pm.resolveActivity(inputs, 0) != null)
            Tile(KEY_INPUTS, getString(R.string.inputs), getDrawable(R.drawable.banner_inputs), true, inputs) else null

        val prefs = getPreferences(MODE_PRIVATE)
        hiddenKeys.clear()
        prefs.getString(KEY_HIDDEN, null)?.split('\n')?.filter { it.isNotEmpty() }?.let { hiddenKeys.addAll(it) }

        // 移過的照存檔順序；沒移過的（例如之後新裝的 app）排在最後，彼此照字母
        val saved = prefs.getString(KEY_ORDER, null)?.split('\n').orEmpty()
        val rank = saved.withIndex().associate { (i, key) -> key to i }
        allTiles = (apps + listOfNotNull(inputsTile)).sortedBy { rank[it.key] ?: Int.MAX_VALUE }
        refresh()
    }

    private fun launch(tile: Tile) {
        try {
            startActivity(tile.intent)
        } catch (e: Exception) { // ActivityNotFoundException、SecurityException
            Toast.makeText(this, "${getString(R.string.launch_failed)} ${tile.label}", Toast.LENGTH_SHORT).show()
        }
    }

    private inner class TileAdapter : BaseAdapter() {
        var items: List<Tile> = emptyList()

        override fun getCount() = items.size
        override fun getItem(position: Int) = items[position]
        override fun getItemId(position: Int) = position.toLong()

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = convertView ?: LayoutInflater.from(parent.context).inflate(R.layout.tile, parent, false)
            val tile = items[position]
            val image = view.findViewById<ImageView>(R.id.image)
            val label = view.findViewById<TextView>(R.id.label)
            image.setImageDrawable(tile.image)
            // 設在 ImageView 上：它沒有背景，半透明不用開離屏緩衝區
            image.alpha = when {
                position == moving -> 0.5f
                showingHidden -> 0.45f
                else -> 1f
            }
            if (tile.isBanner) {
                image.setPadding(0, 0, 0, 0)
                label.visibility = View.GONE
            } else {
                val pad = (18 * parent.resources.displayMetrics.density).toInt()
                image.setPadding(pad, pad, pad, pad)
                label.text = tile.label
                label.visibility = View.VISIBLE
            }
            return view
        }
    }
}
