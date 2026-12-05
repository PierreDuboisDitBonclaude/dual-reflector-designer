
function gb=gaussian_far(A,theta_beam,r, phys,grid,target_power,phase_reference)
  if nargin<6, target_power=[]; end
  if nargin<7, phase_reference='standard_180'; end
  k=phys.k;
  theta=grid.theta_grid;
  phi=grid.phi_grid;
  eta_0_admit=phys.eta_0_admit;

  scale=GaussianFeedScale(A,theta_beam,phys,target_power);
  theta_beam=theta_beam/180*pi;
  common=GaussianFarEnvelope(scale,theta,r,k).*exp(-1j*k.*r);
  if strcmp(phase_reference,'standard_180'), common=-common;
  elseif ~strcmp(phase_reference,'drd_legacy'), error('DRD:GaussianPhase','Unknown Gaussian phase reference.'); end
  E_theta=common.*cos(phi);
  E_phi=-common.*sin(phi);
  E_r=zeros(size(E_phi));

  H_theta=-E_phi*eta_0_admit;
  H_phi=E_theta*eta_0_admit;
  H_r=zeros(size(E_phi));

  E=cat(3,E_r,E_theta,E_phi);
  H=cat(3,H_r,H_theta,H_phi);

  gb.taper=A;
  gb.taper_angle=theta_beam;
  gb.E_r=E_r;
  gb.E_theta=E_theta;
  gb.E_phi=E_phi;
  gb.H_r= H_r;
  gb.H_theta= H_theta;
  gb.H_phi= H_phi;
  gb.E=E;
  gb.H=H;
  gb.r=r;
  gb.grid=grid;
  gb.phys=phys;
  gb.b=scale.b;
  gb.phase_reference=phase_reference;

end

