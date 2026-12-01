// Shared by the vat sheets and the silhouette viewer. Restore the mature pose so a scrub in
// either direction is identical to playback and never accumulates transforms.
export function harvestFrame(index) {
  const step = index - 47;
  return {
    stage: index === 63 ? 0 : Math.min(index / 47, 1) * 63 / 64,
    collect: step > 0 && step < 16 ? step / 15 : 0
  };
}

export function harvestPose(name, group, materials) {
  const ease=(t,a,b)=>{const u=Math.max(0,Math.min(1,(t-a)/(b-a)));return u*u*(3-2*u);};
  const plant=name==='yumako'||name==='jellynut', biter=name==='biter-egg';
  const adult=group.children[1], crop=[];
  const seed=group.children[0], seedScale=seed.scale.clone();
  // The split egg is closed in frame one. Reveal that exact shell from inside
  // the retracting body, keeping its lower pole on the floor once it settles.
  const halves=seed.children.map(pivot=>({pivot,angle:pivot.rotation.clone(),scale:pivot.scale.clone()}));
  const shell=plant?null:halves[0].pivot.children[0].material;
  group.traverse(o=>{if(o.isMesh && (o.material===materials.fruit || o.material===materials.pod))crop.push(o);});
  // Biter abdomen rings are successive meshes; a pentapod's five leg groups
  // rotate about its hub. Keep joints together rather than scattering triangles.
  const sections=plant?crop:biter?adult.children[0].children.filter(o=>o.material===materials.carapace):adult.children.filter(o=>o.isGroup);
  const labels=plant?[name==='yumako'?'Fruit releases in pairs':'Pods release up the stalk','Crop drops · stem draws down','Rootstock clears']:
    biter?['Carapace plates unlock','Plates peel off in sequence','Body collected']:['Five legs fold inward','Limbs separate at the hub','Hub collected'];
  return {labels,draw(t){
    const saved=[];
    const save=o=>saved.push([o,o.position.clone(),o.rotation.clone(),o.scale.clone()]);
    sections.forEach((o,k)=>{
      save(o);
      const start=plant?Math.floor(k/2)*0.08:k*0.04;
      const pull=ease(t,start,0.50+start), clear=ease(t,0.22+start,0.66+start);
      if(plant){o.position.y-=0.31*pull;o.position.x+=0.045*(k%2?1:-1)*pull;}
      else if(biter){o.position.y+=0.085*pull-0.18*clear;o.position.z-=0.055*pull;o.rotation.x-=0.6*pull;}
      else {const joint=o.children[0];save(joint);joint.rotation.z-=1.12*pull;o.position.x+=Math.cos(o.rotation.y)*0.065*clear;o.position.z-=Math.sin(o.rotation.y)*0.065*clear;o.position.y-=0.18*clear;}
      o.scale.multiplyScalar(1-0.999*clear);
    });
    const retract=ease(t,0.49,1);
    save(adult);
    if(plant){adult.scale.y*=1-0.998*retract;adult.scale.x*=1-0.92*retract;adult.scale.z*=1-0.92*retract;
      for(const root of group.children.slice(2)){save(root);root.scale.multiplyScalar(1-0.999*ease(t,0.69,1));}
      save(seed);seed.scale.lerp(seedScale,ease(t,0.32,0.8));
    }else{adult.position.y+=(seed.position.y-adult.position.y)*retract;adult.scale.multiplyScalar(1-0.999*retract);}
    const wasVisible=seed.visible, oldOpacity=shell?.opacity;
    if(shell){
      save(seed);seed.visible=true;shell.opacity=1;
      seed.scale.copy(seedScale).multiplyScalar(ease(t,0.48,0.84));
      seed.position.y+=(adult.position.y-seed.position.y)*(1-retract);
      for(const {pivot,angle,scale} of halves){save(pivot);pivot.rotation.copy(angle);pivot.scale.copy(scale);}
    }
    return ()=>{seed.visible=wasVisible;if(shell)shell.opacity=oldOpacity;for(const [o,pos,rot,scale] of saved){o.position.copy(pos);o.rotation.copy(rot);o.scale.copy(scale);}};
  }};
}
