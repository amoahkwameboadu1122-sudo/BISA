(() => {
  const db = window.supabaseClient;
  if (!db) return;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
  const read = async key => {
    const {data,error} = await db.from("site_content").select("content").eq("key",key).maybeSingle();
    if (error) throw error;
    try { return JSON.parse(data?.content || "[]"); } catch { return []; }
  };
  const write = async (key,value) => {
    const {error} = await db.from("site_content").upsert({key,content:JSON.stringify(value),is_public:true,updated_at:new Date().toISOString()},{onConflict:"key"});
    if (error) throw error;
  };
  async function publicSetup() {
    try {
      const [categories,promos] = await Promise.all([read("marketplace_categories"),read("marketplace_promotions")]);
      const live = Array.isArray(promos) ? promos.filter(x => x && x.active) : [];
      window.BISAMarketplacePromos = live;
      const annotateCards = () => {
        const promosById = new Map(live.map(p => [p.business_id,p]));
        $("[data-business]").forEach(card => {
          if (card.querySelector(".business-promo-badge")) return;
          const promo = promosById.get(card.dataset.business);
          const tag = $(".card-body .tag",card);
          if (promo && tag) { const badge=document.createElement("span"); badge.className="business-promo-badge"; badge.textContent=promo.badge || "FEATURED"; tag.after(badge); }
        });
      };
      annotateCards();
      if (!window.bisaPromoObserver && document.body) {
        window.bisaPromoObserver = new MutationObserver(annotateCards);
        window.bisaPromoObserver.observe(document.body,{childList:true,subtree:true});
      }
      const categoryHost = $("#marketplace-category-links");if(categoryHost){const filter=$("#category-filter");const names=[...new Set([...(Array.isArray(categories)?categories:[]),...(filter?[...filter.options].map(o=>o.value).filter(Boolean):[])])].sort();categoryHost.innerHTML=names.map(c=>'<button type="button" class="market-category-chip" data-market-category="'+esc(c)+'">'+esc(c)+'</button>').join("")||'<p class="muted">Categories will appear as businesses are listed.</p>';$("[data-market-category]",categoryHost).forEach(btn=>btn.addEventListener("click",()=>{if(filter){filter.value=btn.dataset.marketCategory;filter.dispatchEvent(new Event("change",{bubbles:true}));$("#directory-list")?.scrollIntoView({behavior:"smooth",block:"start"});}}));}const select = $("#business-category");
      if (select && Array.isArray(categories) && categories.length) {
        const current = select.value;
        select.innerHTML = '<option value="">Choose a category</option>' + categories.map(c => '<option>'+esc(c)+'</option>').join("") + '<option>Other</option>';
        if (current) select.value = current;
      }
      const owner = $("#owner-business-category");
      if (owner && Array.isArray(categories)) {
        let list = $("#bisa-marketplace-category-options");
        if (!list) { list = document.createElement("datalist"); list.id = "bisa-marketplace-category-options"; owner.after(list); }
        owner.setAttribute("list",list.id);
        list.innerHTML = categories.map(c => '<option value="'+esc(c)+'">').join("");
      }
      const host = $("#marketplace-promotions");
      if (!host || !live.length) return;
      const ids = [...new Set(live.map(x => x.business_id).filter(Boolean))];
      if (!ids.length) return;
      const {data:businesses,error} = await db.from("businesses").select("id,name,image_urls").eq("status","approved").or("listing_plan.eq.contract,listing_expires_at.is.null,listing_expires_at.gt."+new Date().toISOString()).in("id",ids);
      if (error) throw error;
      const map = new Map((businesses || []).map(b => [b.id,b]));
      const visible = live.filter(p => map.has(p.business_id));
      if (!visible.length) return;
      host.innerHTML = '<div class="market-promo-heading"><div><span class="eyebrow">CAMPUS SPOTLIGHT</span><h2>Offers and businesses worth discovering</h2></div><a href="explore.html">Explore all →</a></div><div class="market-promo-grid">' + visible.map(p => {
        const b = map.get(p.business_id), img = (b.image_urls || [])[0];
        return '<a class="market-promo-card" href="explore.html?business='+encodeURIComponent(b.id)+'">'+(img?'<img src="'+esc(img)+'" alt="'+esc(b.name)+'" loading="lazy">':'<div class="market-promo-art">BISA</div>')+'<div><span class="business-promo-badge">'+esc(p.badge || "FEATURED")+'</span><h3>'+esc(p.title)+'</h3><p>'+esc(p.copy)+'</p><strong>'+esc(b.name)+' · View business →</strong></div></a>';
      }).join("") + '</div>';
    } catch (e) { console.warn("BISA marketplace content could not be loaded:",e); }
  }
  async function adminSetup() {
    const categoriesField = $("#marketplace-categories");
    const businessSelect = $("#marketplace-promo-business");
    if (!categoriesField || !businessSelect) return;
    try {
      const cats = await read("marketplace_categories");
      categoriesField.value = (cats.length ? cats : ["Food & snacks","Fashion & beauty","Graphics & creative services","Technology","Books & stationery","Campus services"]).join("\n");
      const {data,error} = await db.from("businesses").select("id,name").eq("status","approved").order("name");
      if (error) throw error;
      businessSelect.innerHTML = '<option value="">Choose an approved business</option>'+(data || []).map(b => '<option value="'+esc(b.id)+'">'+esc(b.name)+'</option>').join("");
      await renderPromos();
    } catch (e) { $("#marketplace-promo-feedback").textContent = e.message; }
  }
  async function renderPromos() {
    const host = $("#marketplace-promo-list");
    if (!host) return;
    const promos = await read("marketplace_promotions");
    host.innerHTML = promos.map((p,i) => '<article class="admin-market-promo"><strong>'+esc(p.title)+'</strong><p>'+esc(p.copy)+' · '+esc(p.badge || "FEATURED")+' · '+(p.active ? "Published" : "Hidden")+'</p><button type="button" data-promo-toggle="'+i+'">'+(p.active ? "Hide" : "Publish")+'</button> <button type="button" data-promo-delete="'+i+'" class="danger">Remove</button></article>').join("") || '<p class="muted">No promotions created yet.</p>';
    $$("[data-promo-toggle]").forEach(btn => btn.onclick = async () => { const a = await read("marketplace_promotions"); a[+btn.dataset.promoToggle].active = !a[+btn.dataset.promoToggle].active; await write("marketplace_promotions",a); renderPromos(); });
    $$("[data-promo-delete]").forEach(btn => btn.onclick = async () => { const a = await read("marketplace_promotions"); a.splice(+btn.dataset.promoDelete,1); await write("marketplace_promotions",a); renderPromos(); });
  }
  $("#marketplace-categories-save")?.addEventListener("click",async () => {
    const values = [...new Set($("#marketplace-categories").value.split("\n").map(x => x.trim()).filter(Boolean))];
    try { await write("marketplace_categories",values); $("#marketplace-categories-feedback").textContent = "Categories saved successfully."; }
    catch(e) { $("#marketplace-categories-feedback").textContent = e.message; }
  });
  $("#marketplace-promo-form")?.addEventListener("submit",async e => {
    e.preventDefault();
    const item = {id:crypto.randomUUID(),title:$("#marketplace-promo-title").value.trim(),copy:$("#marketplace-promo-copy").value.trim(),badge:$("#marketplace-promo-badge").value.trim() || "FEATURED",business_id:$("#marketplace-promo-business").value,active:$("#marketplace-promo-active").checked};
    try { const a = await read("marketplace_promotions"); a.unshift(item); await write("marketplace_promotions",a); $("#marketplace-promo-feedback").textContent = "Promotion saved successfully."; e.target.reset(); $("#marketplace-promo-active").checked = true; renderPromos(); }
    catch(err) { $("#marketplace-promo-feedback").textContent = err.message; }
  });
  $$(".admin-nav[data-view='marketplace']").forEach(btn => btn.addEventListener("click",adminSetup));
  publicSetup();
})();